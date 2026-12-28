import Foundation
import MiraDomain

extension DemoEnvironment: CheckinLogStoring, CheckinServing, CNMissionsServing {
    public func insert(_ log: CheckinLog) async throws {
        checkinLogs.insert(log, at: 0)
    }

    public func recentLogs(limit: Int) async throws -> [CheckinLog] {
        Array(checkinLogs.prefix(limit))
    }

    public func deleteLogs(accountID: UUID) async throws {
        checkinLogs.removeAll { $0.accountID == accountID }
    }

    public func fetchStatus(target: CheckinTarget, timeoutSeconds: TimeInterval?) async throws -> CheckinStatus {
        try await Task.sleep(for: .milliseconds(200))
        return checkinStatuses[target] ?? CheckinStatus(isSignedToday: false, totalSignDays: 10)
    }

    public func performCheckin(
        target: CheckinTarget,
        interactive: Bool,
        timeoutSeconds: TimeInterval?
    ) async throws -> CheckinResult {
        try await Task.sleep(for: .milliseconds(400))
        if simulatedCaptchaPendingKeys.contains(target) {
            if !interactive {
                throw MiraError.captchaRequiredInBackground
            }
            // 前台演示模式首次点击触发模拟安全验证，通过后解除标记。
            simulatedCaptchaPendingKeys.remove(target)
        }
        let current = checkinStatuses[target] ?? CheckinStatus(isSignedToday: false, totalSignDays: 10)
        if current.isSignedToday {
            return CheckinResult(alreadySigned: true, totalSignDays: current.totalSignDays)
        }
        let nextDays = current.totalSignDays + 1
        checkinStatuses[target] = CheckinStatus(
            isSignedToday: true,
            totalSignDays: nextDays,
            missedDays: current.missedDays,
            serverDate: current.serverDate,
            resign: current.resign
        )
        return CheckinResult(alreadySigned: false, totalSignDays: nextDays)
    }

    public func performResign(target: CheckinTarget) async throws -> CheckinResult {
        try await Task.sleep(for: .milliseconds(400))
        guard let current = checkinStatuses[target], let resign = current.resign, current.canResign else {
            throw MiraError.noGameRole
        }
        let nextDays = current.totalSignDays + 1
        let nextMissed = max(0, (current.missedDays ?? 1) - 1)
        checkinStatuses[target] = CheckinStatus(
            isSignedToday: current.isSignedToday,
            totalSignDays: nextDays,
            missedDays: nextMissed,
            serverDate: current.serverDate,
            resign: ResignStatus(
                availableCount: max(0, resign.availableCount - 1),
                dailyRemaining: max(0, resign.dailyRemaining - 1),
                monthlyRemaining: max(0, resign.monthlyRemaining - 1)
            )
        )
        return CheckinResult(alreadySigned: false, totalSignDays: nextDays)
    }

    public func fetchSummary(accountID: UUID) async throws -> CNMissionSummary {
        cnMissionSummary
    }

    public func runDailyMissions(
        accountID: UUID,
        forumID: Int,
        gids: String,
        cancelUpvoteAfter: Bool
    ) async throws -> CNMissionSummary {
        try await Task.sleep(for: .milliseconds(400))
        cnMissionSummary = CNMissionSummary(
            totalPoints: cnMissionSummary.totalPoints + cnMissionSummary.canGetPoints,
            todayTotalPoints: cnMissionSummary.todayTotalPoints,
            alreadyReceivedPoints: cnMissionSummary.todayTotalPoints,
            canGetPoints: 0
        )
        return cnMissionSummary
    }
}
