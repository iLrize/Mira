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
