import Foundation
import MiraDomain
import Synchronization

/// 底层传输执行器：组装 Query/Header/DS、处理 `-110` 退避、OS 区域重定向与网关极验；不依赖换票协调器以避免递归刷新。
public final class CoreTransportExecutor: Sendable {
    private let transport: any HTTPTransporting
    private let sessionStore: any SessionStoring
    private let configProvider: any ProtocolConfigProviding
    private let captchaSolver: (any CaptchaSolving)?
    private let lifecycleID: String
    /// 记录登录/二验临时会话（`.ephemeral`）期间服务端返回的 `x-rpc-ma_passport_region`，
    /// 确保 US / EU 账号在落盘前的多步验证与重试全部命中同一区域节点。
    private let ephemeralOSRegions = Mutex<[String: PassportRegion]>([:])

    public init(
        transport: any HTTPTransporting,
        sessionStore: any SessionStoring,
        configProvider: any ProtocolConfigProviding,
        captchaSolver: (any CaptchaSolving)? = nil,
        lifecycleID: String = UUID().uuidString.lowercased()
    ) {
        self.transport = transport
        self.sessionStore = sessionStore
        self.configProvider = configProvider
        self.captchaSolver = captchaSolver
        self.lifecycleID = lifecycleID
    }

    public func execute<DTO: Decodable & Sendable>(
        _ endpoint: EndpointSpec<DTO>,
        auth: RequestAuthContext = .none,
        extraRetryHeaders: [String: String] = [:],
        maxRetries: Int = 2
    ) async throws -> DTO {
        var attempt = 0
        var retryHeaders = extraRetryHeaders

        while true {
            try Task.checkCancellation()

            let session = try await resolveSession(for: auth)
            let bundle = await configProvider.currentBundle(for: endpoint.region)
            let (finalURL, canonicalQuery) = try buildURLAndCanonicalQuery(
                endpoint: endpoint,
                auth: auth,
                session: session
            )

            var headers = HeaderBuilder.build(
                for: endpoint,
                session: session,
                bundle: bundle,
                lifecycleID: lifecycleID
            )
            if let cookie = CookieBuilder.build(mode: endpoint.resolvedAuthMode, session: session) {
                headers["Cookie"] = cookie
            }
            for (key, value) in retryHeaders {
                headers[key] = value
            }

            let bodyString = endpoint.bodyData.map { String(decoding: $0, as: UTF8.self) } ?? ""
            if let ds = computeDS(
                mode: endpoint.resolvedSignMode,
                platform: session?.deviceState.platform ?? .ios,
                bundle: bundle,
                body: bodyString,
                canonicalQuery: canonicalQuery
            ) {
                headers["DS"] = ds
            }

            let response = try await transport.send(
                url: finalURL,
                method: endpoint.method,
                headers: headers,
                body: endpoint.bodyData,
                timeout: endpoint.overrides.timeoutSeconds ?? 15
            )
            guard (200..<300).contains(response.statusCode) else {
                MiraLog.network.error(
                    "HTTP failure status=\(response.statusCode, privacy: .public) path=\(endpoint.path, privacy: .public)"
                )
                throw MiraError.httpStatus(response.statusCode, endpoint: endpoint.path)
            }

            await syncPassportRegionIfNeeded(
                headers: response.normalizedHeaders,
                auth: auth,
                currentSession: session
            )

            let envelope = try decodeEnvelope(DTO.self, from: response.data, endpoint: endpoint.path)
            if envelope.retcode == 0 {
                if let empty = EmptyDTO() as? DTO {
                    return empty
                }
                guard let payload = envelope.data else {
                    throw MiraError.decodingFailed(
                        endpoint: endpoint.path,
                        detail: "Missing data field for retcode=0"
                    )
                }
                return payload
            }

            if envelope.retcode == -110, attempt < maxRetries {
                let delayMs = 500 * (attempt + 1)
                MiraLog.network.notice(
                    "Rate limited (-110) on path=\(endpoint.path, privacy: .public), backing off \(delayMs, privacy: .public)ms"
                )
                try await Task.sleep(for: .milliseconds(delayMs))
                attempt += 1
                continue
            }

            if attempt < maxRetries,
                let captchaSolver,
                let nextHeaders = try await GatewayCaptchaHandler.resolveIfApplicable(
                    endpoint: endpoint,
                    retcode: envelope.retcode,
                    responseHeaders: response.normalizedHeaders,
                    auth: auth,
                    session: session,
                    solver: captchaSolver,
                    executor: self
                )
            {
                retryHeaders = nextHeaders
                attempt += 1
                continue
            }

            let mappedError = MiraErrorMapper.map(
                profile: endpoint.profile,
                region: endpoint.region,
                endpoint: endpoint.path,
                retcode: envelope.retcode,
                serverMessage: envelope.message,
                responseHeaders: response.normalizedHeaders,
                accountID: session?.id
            )
            MiraLog.network.error(
                "API error path=\(endpoint.path, privacy: .public) retcode=\(envelope.retcode, privacy: .public) code=\(mappedError.diagnosticCode, privacy: .public) msg=\(envelope.message, privacy: .public) detail=\(mappedError.debugDescription, privacy: .public)"
            )
            throw mappedError
        }
    }

    public func resolvedEphemeralOSRegion(for deviceID: String) -> PassportRegion? {
        ephemeralOSRegions.withLock { $0[deviceID] }
    }

    private func resolveSession(for auth: RequestAuthContext) async throws -> AccountSession? {
        switch auth {
        case .none:
            return nil
        case .account(let accountID):
            return try await sessionStore.session(id: accountID)
        case .ephemeral(let session):
            return session
        }
    }

    private func buildURLAndCanonicalQuery<DTO>(
        endpoint: EndpointSpec<DTO>,
        auth: RequestAuthContext,
        session: AccountSession?
    ) throws -> (URL, String) {
        // 仅在未落盘的临时登录会话（.ephemeral）中读取握手期动态重定向区域，避免污染已持久化的正式账号。
        let ephemeralRegion: PassportRegion? =
            if case .ephemeral(let ephemeralSession) = auth {
                resolvedEphemeralOSRegion(for: ephemeralSession.deviceState.porteDeviceID)
            } else {
                nil
            }
        let effectiveOSRegion = ephemeralRegion ?? session?.regionContext.osPassportRegion
        let baseURL = endpoint.host.baseURL(
            for: endpoint.region,
            osPassportRegion: effectiveOSRegion
        )
        let sortedItems = endpoint.queryItems.sorted { lhs, rhs in
            lhs.name.utf16.lexicographicallyPrecedes(rhs.name.utf16)
        }
        let canonicalQuery = DSSigner.canonicalQueryString(from: sortedItems)

        guard var components = URLComponents(string: baseURL + endpoint.path) else {
            throw MiraError.decodingFailed(endpoint: endpoint.path, detail: "Invalid endpoint URL")
        }
        if !sortedItems.isEmpty {
            // URLComponents.queryItems 默认不编码 Base64 中的 '+'，会导致抽卡 authkey 验签失败，
            // 因此显式使用严格 Query 值编码表构造 percentEncodedQuery。
            components.percentEncodedQuery = sortedItems.map { item in
                let encodedKey = encodeQueryComponent(item.name)
                let encodedValue = encodeQueryComponent(item.value ?? "")
                return "\(encodedKey)=\(encodedValue)"
            }.joined(separator: "&")
        }
        guard let url = components.url else {
            throw MiraError.decodingFailed(endpoint: endpoint.path, detail: "Failed to build final URL")
        }
        return (url, canonicalQuery)
    }

    private func encodeQueryComponent(_ raw: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=/;?#")
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }

    private func computeDS(
        mode: SignMode,
        platform: DevicePlatform,
        bundle: ProtocolVersionBundle,
        body: String,
        canonicalQuery: String
    ) -> String? {
        switch mode {
        case .unsigned:
            return nil
        case .porteDS2:
            let salt = platform == .ios ? bundle.iosPorteSalt : bundle.androidPorteSalt
            return DSSigner.signPorteDS2(salt: salt, body: body, sortedQuery: canonicalQuery)
        case .appDS1:
            let salt = platform == .ios ? bundle.iosDS1Salt : bundle.androidDS1Salt
            guard let salt else {
                return nil
            }
            return DSSigner.signDS1(salt: salt, platform: platform)
        case .appDS2:
            let salt = platform == .ios ? bundle.iosDS2Salt : bundle.androidDS2Salt
            return DSSigner.signDS2(salt: salt, body: body, sortedQuery: canonicalQuery)
        case .webDS2:
            return DSSigner.signDS2(salt: bundle.h5DS2Salt, body: body, sortedQuery: canonicalQuery)
        }
    }

    private func decodeEnvelope<DTO: Decodable & Sendable>(
        _ type: DTO.Type,
        from data: Data,
        endpoint: String
    ) throws -> APIEnvelope<DTO> {
        do {
            return try JSONDecoder().decode(APIEnvelope<DTO>.self, from: data)
        } catch {
            // 若业务报错且 data 结构与成功 DTO 不同，回退解码仅取 retcode + message，避免丢失真实错误码。
            if let fallback = try? JSONDecoder().decode(APIEnvelope<EmptyDTO>.self, from: data),
                fallback.retcode != 0
            {
                return APIEnvelope(retcode: fallback.retcode, message: fallback.message, data: nil)
            }
            throw MiraError.decodingFailed(endpoint: endpoint, detail: error.localizedDescription)
        }
    }

    private func syncPassportRegionIfNeeded(
        headers: [String: String],
        auth: RequestAuthContext,
        currentSession: AccountSession?
    ) async {
        guard let rawRegion = headers["x-rpc-ma_passport_region"]?.uppercased(),
            let newRegion = PassportRegion(rawValue: rawRegion)
        else {
            return
        }

        switch auth {
        case .ephemeral(let ephemeralSession) where ephemeralSession.region == .os:
            let deviceID = ephemeralSession.deviceState.porteDeviceID
            let previous = ephemeralOSRegions.withLock { table -> PassportRegion? in
                if table.count >= 32, table[deviceID] == nil {
                    table.removeAll(keepingCapacity: true)
                }
                let old = table[deviceID]
                table[deviceID] = newRegion
                return old
            }
            if previous != newRegion {
                MiraLog.auth.info(
                    "Updated ephemeral OS passport region to \(newRegion.rawValue, privacy: .public)"
                )
            }

        case .account(let accountID):
            guard currentSession?.region == .os,
                currentSession?.regionContext.osPassportRegion != newRegion
            else {
                return
            }
            do {
                // 重新读取最新持久化会话后再更新 regionContext，避免并发换票或改备注期间被请求前的旧快照覆盖。
                guard var latest = try await sessionStore.session(id: accountID),
                    latest.region == .os,
                    latest.regionContext.osPassportRegion != newRegion
                else {
                    return
                }
                latest.regionContext = .os(passportRegion: newRegion)
                latest.updatedAt = Date()
                try await sessionStore.upsert(latest)
                MiraLog.auth.info(
                    "Updated OS passport region to \(newRegion.rawValue, privacy: .public) for account=\(MiraLog.shortID(accountID), privacy: .public)"
                )
            } catch {
                MiraLog.storage.error(
                    "Failed to persist OS passport region: \(error.localizedDescription, privacy: .public)"
                )
            }

        default:
            return
        }
    }
}
