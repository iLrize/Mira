import Foundation
import MiraDomain
import MiraNetwork

/// 网页登录、手动导入与 CN 扫码登录的协议编排服务。
public final class AccountAuthService: Sendable {
    public struct CNQRSession: Sendable {
        public let ticket: QRLoginTicket
        public let ephemeralSession: AccountSession
        public let deviceState: AccountDeviceState
    }

    public enum QRPollEvent: Sendable {
        case waiting(remainingSeconds: Int)
        case scanned(remainingSeconds: Int)
        case confirmed(AuthenticatedCredentials)
        case expired
        case cancelledOnDevice
        case riskBlocked
    }

    private let porteAPI: PorteSessionAPI
    private let deviceFPService: DeviceFPService?

    public init(porteAPI: PorteSessionAPI, deviceFPService: DeviceFPService? = nil) {
        self.porteAPI = porteAPI
        self.deviceFPService = deviceFPService
    }

    public func verifyWebCookies(region: AccountRegion, cookies: [HTTPCookie]) async throws -> AuthenticatedCredentials
    {
        let allowedDomains =
            region == .cn
            ? ["mihoyo.com", "miyoushe.com"]
            : ["hoyolab.com", "hoyoverse.com"]
        var map: [String: String] = [:]
        for cookie in cookies {
            let domain = cookie.domain.lowercased()
            if allowedDomains.contains(where: { domain.hasSuffix($0) }) {
                map[cookie.name] = cookie.value
            }
        }

        let ltoken = map["ltoken_v2"] ?? map["ltoken"]
        let cookieToken = map["cookie_token_v2"] ?? map["cookie_token"]
        let mid = map["ltmid_v2"] ?? map["account_mid_v2"] ?? ""
        let aid = map["ltuid_v2"] ?? map["account_id_v2"] ?? map["ltuid"] ?? map["account_id"] ?? ""
        guard !(ltoken ?? "").isEmpty || !(cookieToken ?? "").isEmpty, !mid.isEmpty else {
            throw MiraError.invalidCredentialFormat
        }

        let osRegion = map["ma_passport_region"].flatMap { PassportRegion(rawValue: $0.uppercased()) } ?? .sg
        let regionContext: RegionContext = region == .cn ? .cn : .os(passportRegion: osRegion)
        let tempDevice = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)
        let tempSession = AccountSession(
            regionContext: regionContext,
            aid: aid,
            mid: mid,
            displayName: aid,
            credentialTier: .webCookieOnly,
            ltokenV2: ltoken,
            cookieTokenV2: cookieToken,
            deviceState: tempDevice
        )
        let verifiedUser = try await porteAPI.verifyWebCookie(session: tempSession)
        let finalRegionContext: RegionContext =
            region == .cn
            ? .cn
            : .os(passportRegion: porteAPI.resolvedOSPassportRegion(for: tempSession))
        return AuthenticatedCredentials(
            regionContext: finalRegionContext,
            aid: verifiedUser.aid.isEmpty ? aid : verifiedUser.aid,
            mid: verifiedUser.mid.isEmpty ? mid : verifiedUser.mid,
            displayName: verifiedUser.displayName,
            credentialTier: .webCookieOnly,
            ltokenV2: ltoken,
            cookieTokenV2: cookieToken
        )
    }

    public func verifyManualCredentials(
        region: AccountRegion, rawInput: String
    ) async throws -> AuthenticatedCredentials {
        let pairs = CredentialTextParser.parseKeyValuePairs(from: rawInput)
        let stoken = pairs["stoken"] ?? pairs["stoken_v2"]
        let ltoken = pairs["ltoken_v2"] ?? pairs["ltoken"]
        let cookieToken = pairs["cookie_token_v2"] ?? pairs["cookie_token"]
        let mid = pairs["mid"] ?? pairs["stmid"] ?? pairs["ltmid_v2"] ?? pairs["account_mid_v2"] ?? ""
        let aid =
            pairs["stuid"] ?? pairs["ltuid_v2"] ?? pairs["account_id_v2"] ?? pairs["ltuid"] ?? pairs["account_id"] ?? ""
        let osRegion = pairs["ma_passport_region"].flatMap { PassportRegion(rawValue: $0.uppercased()) } ?? .sg
        let regionContext: RegionContext = region == .cn ? .cn : .os(passportRegion: osRegion)
        let device = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)

        if let stoken, !stoken.isEmpty, !mid.isEmpty {
            let temp = AccountSession(
                regionContext: regionContext,
                aid: aid,
                mid: mid,
                displayName: aid,
                credentialTier: .fullSToken,
                stoken: stoken,
                ltokenV2: ltoken,
                cookieTokenV2: cookieToken,
                deviceState: device
            )
            let userInfo = try await porteAPI.verifySToken(session: temp)
            let finalRegionContext: RegionContext =
                region == .cn
                ? .cn
                : .os(passportRegion: porteAPI.resolvedOSPassportRegion(for: temp))
            return AuthenticatedCredentials(
                regionContext: finalRegionContext,
                aid: userInfo.aid,
                mid: userInfo.mid,
                displayName: userInfo.displayName,
                credentialTier: .fullSToken,
                stoken: stoken,
                ltokenV2: ltoken,
                cookieTokenV2: cookieToken
            )
        }

        guard !(ltoken ?? "").isEmpty || !(cookieToken ?? "").isEmpty, !mid.isEmpty else {
            throw MiraError.invalidCredentialFormat
        }
        let temp = AccountSession(
            regionContext: regionContext,
            aid: aid,
            mid: mid,
            displayName: aid,
            credentialTier: .webCookieOnly,
            ltokenV2: ltoken,
            cookieTokenV2: cookieToken,
            deviceState: device
        )
        let userInfo = try await porteAPI.verifyWebCookie(session: temp)
        let finalRegionContext: RegionContext =
            region == .cn
            ? .cn
            : .os(passportRegion: porteAPI.resolvedOSPassportRegion(for: temp))
        return AuthenticatedCredentials(
            regionContext: finalRegionContext,
            aid: userInfo.aid.isEmpty ? aid : userInfo.aid,
            mid: userInfo.mid.isEmpty ? mid : userInfo.mid,
            displayName: userInfo.displayName,
            credentialTier: .webCookieOnly,
            ltokenV2: ltoken,
            cookieTokenV2: cookieToken
        )
    }

    /// 预签发 CN 设备指纹并创建扫码会话，登录后沿用同一指纹。
    public func createCNQRSession() async throws -> CNQRSession {
        guard let deviceFPService else {
            throw MiraError.deviceFPMissing
        }
        let initialDevice = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)
        let readyDevice = try await deviceFPService.ensureFingerprint(for: initialDevice, region: .cn)
        let ephemeral = AccountSession(
            regionContext: .cn,
            aid: "",
            mid: "",
            displayName: "",
            credentialTier: .fullSToken,
            deviceState: readyDevice
        )
        let ticket = try await porteAPI.createCNQRLogin(ephemeralSession: ephemeral)
        return CNQRSession(ticket: ticket, ephemeralSession: ephemeral, deviceState: readyDevice)
    }

    /// 2s 轮询 CN 扫码状态；`-3503` 容忍连续 2 次，第 3 次返回 `.riskBlocked`。
    public func pollCNQRSession(
        _ session: CNQRSession,
        onEvent: @MainActor (QRPollEvent) async throws -> Void
    ) async throws {
        var remaining = max(session.ticket.remainingSeconds(), 1)
        var consecutiveRiskErrors = 0

        while remaining > 0 {
            try Task.checkCancellation()
            try await Task.sleep(for: .seconds(2))
            remaining = session.ticket.remainingSeconds()

            do {
                let state = try await porteAPI.queryCNQRLoginStatus(
                    ticket: session.ticket.ticket,
                    ephemeralSession: session.ephemeralSession
                )
                consecutiveRiskErrors = 0
                switch state {
                case .created:
                    try await onEvent(.waiting(remainingSeconds: remaining))
                case .scanned:
                    try await onEvent(.scanned(remainingSeconds: remaining))
                case .confirmed(let stoken, let userInfo):
                    let credentials = AuthenticatedCredentials(
                        regionContext: .cn,
                        aid: userInfo.aid,
                        mid: userInfo.mid,
                        displayName: userInfo.displayName,
                        credentialTier: .fullSToken,
                        stoken: stoken,
                        usedDeviceState: session.deviceState
                    )
                    try await onEvent(.confirmed(credentials))
                    return
                }
            } catch MiraError.serverError(let retcode, _, _) where retcode == -3503 {
                consecutiveRiskErrors += 1
                if consecutiveRiskErrors >= 3 {
                    try await onEvent(.riskBlocked)
                    return
                }
            } catch MiraError.qrExpired {
                try await onEvent(.expired)
                return
            } catch MiraError.qrCancelledOnDevice {
                try await onEvent(.cancelledOnDevice)
                return
            }
        }

        try await onEvent(.expired)
    }
}
