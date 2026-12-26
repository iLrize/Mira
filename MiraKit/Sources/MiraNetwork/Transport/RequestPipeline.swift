import Foundation
import MiraDomain

/// 通用请求管线：网页态遇 `-100` 且持有 `fullSToken` 时自动单飞换票并重试一次。
public final class RequestPipeline: Sendable {
    public let executor: CoreTransportExecutor
    public let refreshCoordinator: SessionRefreshCoordinator
    private let sessionStore: any SessionStoring

    public init(
        executor: CoreTransportExecutor,
        refreshCoordinator: SessionRefreshCoordinator,
        sessionStore: any SessionStoring
    ) {
        self.executor = executor
        self.refreshCoordinator = refreshCoordinator
        self.sessionStore = sessionStore
    }

    public func execute<DTO: Decodable & Sendable>(
        _ endpoint: EndpointSpec<DTO>,
        auth: RequestAuthContext = .none,
        extraRetryHeaders: [String: String] = [:],
        maxRetries: Int = 2
    ) async throws -> DTO {
        do {
            return try await executor.execute(
                endpoint,
                auth: auth,
                extraRetryHeaders: extraRetryHeaders,
                maxRetries: maxRetries
            )
        } catch MiraError.sessionExpired(let accountID) {
            guard endpoint.shouldAutoRefresh,
                case .account(let targetAccountID) = auth,
                let session = try await sessionStore.session(id: targetAccountID),
                session.credentialTier == .fullSToken
            else {
                throw MiraError.sessionExpired(accountID: accountID)
            }

            MiraLog.auth.notice(
                "Attempting single-flight web token refresh after -100 for account=\(MiraLog.shortID(targetAccountID), privacy: .public)"
            )
            _ = try await refreshCoordinator.refreshWebTokens(for: targetAccountID)
            return try await executor.execute(
                endpoint,
                auth: auth,
                extraRetryHeaders: extraRetryHeaders,
                maxRetries: maxRetries
            )
        }
    }
}
