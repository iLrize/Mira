import Foundation

/// 跨进程应用内深链规范（供本地通知点击路由至目标页面）。
public enum MiraDeepLink {
    public static let scheme = "mira"

    public static var todayURL: URL? {
        URL(string: "\(scheme)://today")
    }

    public enum Route: Sendable, Equatable {
        case today
    }

    public static func parse(_ url: URL) -> Route? {
        guard url.scheme?.lowercased() == scheme else {
            return nil
        }
        switch url.host?.lowercased() {
        case "today":
            return .today
        default:
            return nil
        }
    }
}
