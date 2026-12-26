import Foundation
import MiraDomain

/// 按 `accountID` 合并并发 `-100` 换票的单飞协调器；直接依赖 `CoreTransportExecutor` 避免递归换票。
public actor SessionRefreshCoordinator {
    private var inFlightTasks: [UUID: Task<AccountSession, Error>] = [:]
    private let sessionStore: any SessionStoring
    private let executor: CoreTransportExecutor

    public init(sessionStore: any SessionStoring, executor: CoreTransportExecutor) {
        self.sessionStore = sessionStore
        self.executor = executor
    }

    /// 凭 `stoken` 换取最新 `cookie_token_v2` 与 `ltoken_v2` 并落盘。
    /// 同一账号并发进入的多个调用方会共享同一个在途网络任务。
    public func refreshWebTokens(for accountID: UUID) async throws -> AccountSession {
        if let existing = inFlightTasks[accountID] {
            return try await existing.value
        }

        let task = Task<AccountSession, Error> {
            guard let session = try await sessionStore.session(id: accountID) else {
                throw MiraError.sessionExpired(accountID: accountID)
            }
            guard session.credentialTier == .fullSToken, let stoken = session.stoken, !stoken.isEmpty else {
                throw MiraError.sessionExpired(accountID: accountID)
            }

            let newCookieToken: String?
            let newLtoken: String?
            switch session.regionContext {
            case .cn:
                let cookieSpec = try CNPorteEndpoints.exchangeToken(mid: session.mid, stoken: stoken, dstTokenType: 4)
                let ltokenSpec = try CNPorteEndpoints.exchangeToken(mid: session.mid, stoken: stoken, dstTokenType: 2)
                newCookieToken = try await executor.execute(cookieSpec, auth: .ephemeral(session)).token.token
                newLtoken = try await executor.execute(ltokenSpec, auth: .ephemeral(session)).token.token

            case .os:
                let spec = try OSPorteEndpoints.getBySToken(dstTokenTypes: [2, 4])
                let response = try await executor.execute(spec, auth: .ephemeral(session))
                newLtoken = response.tokens.first(where: { $0.tokenType == 2 })?.token
                newCookieToken = response.tokens.first(where: { $0.tokenType == 4 })?.token
                guard !(newLtoken ?? "").isEmpty || !(newCookieToken ?? "").isEmpty else {
                    throw MiraError.sessionExpired(accountID: accountID)
                }
            }

            // 落盘前重读最新会话，避免换票在途期间用户修改的备注或重新签发的设备指纹被旧快照覆盖。
            var latest = try await sessionStore.session(id: accountID) ?? session
            let now = Date()
            if let newCookieToken, !newCookieToken.isEmpty {
                latest.cookieTokenV2 = newCookieToken
                latest.cookieTokenUpdatedAt = now
            }
            if let newLtoken, !newLtoken.isEmpty {
                latest.ltokenV2 = newLtoken
                latest.ltokenUpdatedAt = now
            }
            latest.updatedAt = now
            try await sessionStore.upsert(latest)
            MiraLog.auth.info(
                "Refreshed web tokens for account=\(MiraLog.shortID(accountID), privacy: .public) region=\(latest.region.rawValue, privacy: .public)"
            )
            return latest
        }

        inFlightTasks[accountID] = task
        defer { inFlightTasks[accountID] = nil }
        return try await task.value
    }

    /// 主动预刷新策略：CN 距上次换票超过 36 小时、OS 超过 10 分钟时静默刷新，减少业务中触发 `-100`。
    public func preRefreshIfNeeded(for accountID: UUID, now: Date = Date()) async {
        guard let session = try? await sessionStore.session(id: accountID),
            session.credentialTier == .fullSToken
        else {
            return
        }
        let threshold: TimeInterval = session.region == .cn ? 36 * 3_600 : 10 * 60
        if let updatedAt = session.cookieTokenUpdatedAt, now.timeIntervalSince(updatedAt) < threshold {
            return
        }
        _ = try? await refreshWebTokens(for: accountID)
    }
}
