import Foundation

public protocol CheckinLogStoring: Sendable {
    func insert(_ log: CheckinLog) async throws
    func recentLogs(limit: Int) async throws -> [CheckinLog]
    func deleteLogs(accountID: UUID) async throws
}

public protocol CheckinServing: Sendable {
    func fetchStatus(target: CheckinTarget, timeoutSeconds: TimeInterval?) async throws -> CheckinStatus
    /// `interactive == false` 时遇极验立即抛 `captchaRequiredInBackground`，避免后台阻塞超时。
    func performCheckin(
        target: CheckinTarget,
        interactive: Bool,
        timeoutSeconds: TimeInterval?
    ) async throws -> CheckinResult
    func performResign(target: CheckinTarget) async throws -> CheckinResult
}

public protocol CNMissionsServing: Sendable {
    func fetchSummary(accountID: UUID) async throws -> CNMissionSummary
    func runDailyMissions(
        accountID: UUID,
        forumID: Int,
        gids: String,
        cancelUpvoteAfter: Bool
    ) async throws -> CNMissionSummary
}
