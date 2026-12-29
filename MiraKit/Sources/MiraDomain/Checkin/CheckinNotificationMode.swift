import Foundation

public enum CheckinNotificationConstants {
    public static let categoryID = "mira.checkin.result"
    public static let targetTabKey = "mira_target_tab"
    public static let targetTabTodayValue = "today"
}

/// 后台定时或小组件静默签到完成后的应用原生通知策略。
public enum CheckinNotificationMode: String, Sendable, Codable, CaseIterable, Identifiable, Hashable {
    case all
    case issuesOnly
    case off

    public var id: String { rawValue }
}

/// 小组件静默签到状态与 30 分钟节流规则。
public struct WidgetSilentCheckinState: Sendable, Equatable, Hashable {
    public let isEnabled: Bool
    public let lastCompletedDay: String?
    public let lastAttemptTimestamp: TimeInterval

    public init(
        isEnabled: Bool = true,
        lastCompletedDay: String? = nil,
        lastAttemptTimestamp: TimeInterval = 0
    ) {
        self.isEnabled = isEnabled
        self.lastCompletedDay = lastCompletedDay
        self.lastAttemptTimestamp = lastAttemptTimestamp
    }

    /// 判定当前时刻是否允许发起一次顺带静默签到：
    /// 1) 开关开启；2) 今日（北京时间）尚未全部签完；3) 距上次尝试超过 30 分钟，防止高频重试。
    public func shouldAttemptNow(now: Date = Date()) -> Bool {
        guard isEnabled else { return false }
        let todayKey = MiHoYoClock.shanghaiDateString(for: now)
        if lastCompletedDay == todayKey {
            return false
        }
        if lastAttemptTimestamp > 0, now.timeIntervalSince1970 - lastAttemptTimestamp < 1_800 {
            return false
        }
        return true
    }
}
