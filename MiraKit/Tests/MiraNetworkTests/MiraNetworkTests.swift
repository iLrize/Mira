import Foundation
import MiraDomain
import MiraStorage
import Synchronization
import Testing

@testable import MiraNetwork

/// 可编程离线 HTTP Mock，用于验证单飞换票、风控重发、Query 编码与取消穿透。
private final class MockHTTPTransport: HTTPTransporting, Sendable {
    typealias Handler = @Sendable (URL, HTTPMethod, [String: String], Data?) async throws -> RawHTTPResponse

    private struct State: Sendable {
        var callCount = 0
        var recordedPaths: [String] = []
    }

    private let state = Mutex(State())
    private let handler: Handler

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    var recordedPaths: [String] {
        state.withLock { $0.recordedPaths }
    }

    func send(
        url: URL,
        method: HTTPMethod,
        headers: [String: String],
        body: Data?,
        timeout: TimeInterval
    ) async throws -> RawHTTPResponse {
        state.withLock { current in
            current.callCount += 1
            current.recordedPaths.append(url.path)
        }
        return try await handler(url, method, headers, body)
    }
}

@Suite("MiraNetwork 签名、加密、错误分域与单飞换票验证")
struct MiraNetworkTests {
    @Test("DSSigner 严格命中两组官方 DS2 MD5 回归向量且 Query 按 UTF-16 排序")
    func ds2RegressionVectors() {
        let cnIOS = DSSigner.signDS2(
            salt: BundledProtocolConfig.cnBundle.iosDS2Salt,
            body: "a=1",
            sortedQuery: "b=2",
            timestamp: 1_797_330_056,
            random: "156869"
        )
        #expect(cnIOS == "1797330056,156869,735fae9d4d743d31994e2f5464974290")

        let cnH5 = DSSigner.signDS2(
            salt: BundledProtocolConfig.cnBundle.h5DS2Salt,
            body: "a=1",
            sortedQuery: "b=2",
            timestamp: 1_797_330_056,
            random: "156869"
        )
        #expect(cnH5 == "1797330056,156869,3c131f6b0408759367894c89f438653f")

        let query = DSSigner.canonicalQueryString(from: [
            URLQueryItem(name: "uid", value: "10001"),
            URLQueryItem(name: "act_id", value: "e123"),
            URLQueryItem(name: "B", value: "1"),
        ])
        // UTF-16 中大写 'B'(66) 排在小写 'a'(97) 之前。
        #expect(query == "B=1&act_id=e123&uid=10001")
    }

    @Test("RSACipher CN 1024-bit 与 OS 2048-bit 公钥正常加密并产出标准长度密文")
    func rsaEncryptionLengths() throws {
        let cnCipher = try RSACipher.encrypt("13800138000", region: .cn)
        let cnBytes = try #require(Data(base64Encoded: cnCipher))
        #expect(cnBytes.count == 128)

        let osCipher = try RSACipher.encrypt("user@example.com", region: .os)
        let osBytes = try #require(Data(base64Encoded: osCipher))
        #expect(osBytes.count == 256)
    }

    @Test("MiraErrorMapper 按 Profile 隔离 -100：抽卡域不误判为登录过期")
    func errorMapperIsolatesGachaMinus100() {
        let accountID = UUID()
        let gachaError = MiraErrorMapper.map(
            profile: .operation,
            region: .cn,
            endpoint: "/common/gacha_record/api/getGachaLog",
            retcode: -100,
            serverMessage: "authkey error",
            responseHeaders: [:],
            accountID: accountID
        )
        #expect(gachaError == .gachaAuthKeyInvalid)

        let checkinError = MiraErrorMapper.map(
            profile: .checkin,
            region: .cn,
            endpoint: "/event/luna/hk4e/sign",
            retcode: -100,
            serverMessage: "not logged in",
            responseHeaders: [:],
            accountID: accountID
        )
        #expect(checkinError == .sessionExpired(accountID: accountID))
    }

    @Test("SessionRefreshCoordinator 并发 -100 触发单飞合并，10 个并发请求只发起 1 轮换票")
    func singleFlightRefreshOnConcurrentMinus100() async throws {
        let keychain = SharedKeychainStore(backend: InMemoryKeychainBackend())
        let device = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)
        let session = AccountSession(
            regionContext: .os(passportRegion: .sg),
            aid: "88888",
            mid: "mid_os_test",
            displayName: "u***@example.com",
            credentialTier: .fullSToken,
            stoken: "v2_valid_stoken",
            ltokenV2: "v2_old_ltoken",
            cookieTokenV2: "v2_old_cookie",
            deviceState: device
        )
        try await keychain.upsert(session)

        let exchangeCounter = Mutex(0)
        let transport = MockHTTPTransport { url, _, headers, _ in
            if url.path == "/account/ma-passport/token/getBySToken" {
                exchangeCounter.withLock { $0 += 1 }
                try await Task.sleep(for: .milliseconds(40))
                let json = """
                    {"retcode":0,"message":"OK","data":{"tokens":[{"token_type":2,"token":"v2_new_ltoken"},{"token_type":4,"token":"v2_new_cookie"}]}}
                    """
                return RawHTTPResponse(statusCode: 200, normalizedHeaders: [:], data: Data(json.utf8))
            }

            if headers["Cookie"]?.contains("v2_new_cookie") == true {
                let okJSON = #"{"retcode":0,"message":"OK","data":{"value":"ok"}}"#
                return RawHTTPResponse(statusCode: 200, normalizedHeaders: [:], data: Data(okJSON.utf8))
            }
            let expiredJSON = #"{"retcode":-100,"message":"not logged in","data":null}"#
            return RawHTTPResponse(statusCode: 200, normalizedHeaders: [:], data: Data(expiredJSON.utf8))
        }

        let executor = CoreTransportExecutor(
            transport: transport,
            sessionStore: keychain,
            configProvider: BundledProtocolConfig()
        )
        let coordinator = SessionRefreshCoordinator(sessionStore: keychain, executor: executor)
        let pipeline = RequestPipeline(executor: executor, refreshCoordinator: coordinator, sessionStore: keychain)

        struct PingDTO: Decodable, Sendable {
            let value: String
        }
        let spec = EndpointSpec<PingDTO>(
            region: .os,
            host: .checkin,
            path: "/event/sol/info",
            method: .get,
            profile: .checkin
        )

        try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    try await pipeline.execute(spec, auth: .account(session.id)).value
                }
            }
            var results: [String] = []
            for try await value in group {
                results.append(value)
            }
            #expect(results.count == 10)
            #expect(results.allSatisfy { $0 == "ok" })
        }

        // 10 个并发请求同时撞 -100，底层换票接口必须仅被调用 1 次。
        #expect(exchangeCounter.withLock { $0 } == 1)
        let updated = try await keychain.session(id: session.id)
        #expect(updated?.cookieTokenV2 == "v2_new_cookie")
        #expect(updated?.ltokenV2 == "v2_new_ltoken")
    }

    @Test("CN createQRLogin 真实线上响应（无顶层 expire/created_at）可无损解码并从 URL 解析过期时间")
    func cnQRCreateRealWireSchemaDecoding() throws {
        let realWireJSON = """
            {"retcode":0,"message":"OK","data":{"url":"https://user.mihoyo.com/login-platform/mobile.html?expire=1798437261&tk=51061631-82d0-4fdd-9eaa-f0235d278ab6&token_types=1#/login/qr","ticket":"51061631-82d0-4fdd-9eaa-f0235d278ab6"}}
            """
        let envelope = try JSONDecoder().decode(APIEnvelope<CNCreateQRDTO>.self, from: Data(realWireJSON.utf8))
        let dto = try #require(envelope.data)
        #expect(dto.ticket == "51061631-82d0-4fdd-9eaa-f0235d278ab6")

        let baseNow = Date(timeIntervalSince1970: 1_798_437_141)
        let expiresAt = QRLoginTicket.resolveExpirationDate(from: dto.url, now: baseNow)
        let ticket = QRLoginTicket(url: dto.url, ticket: dto.ticket, expiresAt: expiresAt)
        #expect(ticket.remainingSeconds(from: baseNow) == 120)
    }

    @Test("DeviceFPExtFieldsBuilder iOS 全字段输出字符串避免 getFp code=500，且严格按白名单裁剪")
    func deviceFPExtFieldsBuilderTypesAndWhitelist() throws {
        let iosDevice = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)
        let whitelist = ["IDFV", "cpuCores", "screenBrightness", "isJailBreak", "appInstallTimeDiff"]
        let jsonStr = try DeviceFPExtFieldsBuilder.buildJSON(
            state: iosDevice,
            region: .cn,
            whitelist: whitelist
        )
        let parsed = try #require(
            JSONSerialization.jsonObject(with: Data(jsonStr.utf8)) as? [String: Any]
        )
        #expect(Set(parsed.keys) == Set(whitelist))
        #expect(parsed["cpuCores"] as? String == "6")
        #expect(parsed["isJailBreak"] as? String == "0")
        #expect(parsed["screenBrightness"] as? String == "0.5")
        #expect(parsed["appInstallTimeDiff"] is String)

        let androidDevice = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultAndroid)
        let androidJSON = try DeviceFPExtFieldsBuilder.buildJSON(
            state: androidDevice,
            region: .cn,
            whitelist: ["sdCapacity", "isRoot", "ramCapacity"]
        )
        let androidParsed = try #require(
            JSONSerialization.jsonObject(with: Data(androidJSON.utf8)) as? [String: Any]
        )
        #expect(androidParsed["sdCapacity"] is Int64 || androidParsed["sdCapacity"] is Int)
        #expect(androidParsed["isRoot"] as? Int == 0)
        #expect(androidParsed["ramCapacity"] as? String == "16384")

        // 验证 Android 覆盖整型字段时保持数值类型、iOS 保持字符串，且 JSON 批量导入能兼容多种字面量类型。
        let iosDescriptors = DeviceFPExtFieldsBuilder.defaultFieldDescriptors(
            for: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0"
        )
        let androidDescriptors = DeviceFPExtFieldsBuilder.defaultFieldDescriptors(
            for: .android,
            deviceName: "Pixel 9 Pro",
            deviceModel: "Pixel 9 Pro",
            sysVersion: "15"
        )
        #expect(iosDescriptors.count >= 30)
        #expect(androidDescriptors.count >= 50)

        let imported = try DeviceFPExtFieldsBuilder.parseExtFieldsJSON(
            #"{"brand":"xiaomi","isRoot":0,"batteryStatus":92,"hasKeyboard":false}"#
        )
        #expect(imported["brand"] == "xiaomi")
        #expect(imported["isRoot"] == "0")
        #expect(imported["batteryStatus"] == "92")
        #expect(imported["hasKeyboard"] == "0")

        let overriddenAndroid = try DeviceFPExtFieldsBuilder.buildJSON(
            state: androidDevice,
            region: .cn,
            whitelist: ["brand", "isRoot", "batteryStatus"],
            overrides: imported
        )
        let overriddenParsed = try #require(
            JSONSerialization.jsonObject(with: Data(overriddenAndroid.utf8)) as? [String: Any]
        )
        #expect(overriddenParsed["brand"] as? String == "xiaomi")
        #expect(overriddenParsed["isRoot"] as? Int == 0)
        #expect(overriddenParsed["batteryStatus"] as? Int == 92)
    }
}
