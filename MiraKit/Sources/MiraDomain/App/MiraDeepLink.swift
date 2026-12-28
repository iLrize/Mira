import Foundation

/// 跨进程应用内深链规范（供桌面/锁屏小组件与本地通知点击路由至目标页面）。
public enum MiraDeepLink {
    public static let scheme = "mira"

    public static func notesURL(game: GameID, uid: String?) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "notes"
        var items = [URLQueryItem(name: "game", value: game.rawValue)]
        if let uid, !uid.isEmpty {
            items.append(URLQueryItem(name: "uid", value: uid))
        }
        components.queryItems = items
        return components.url
    }

    public static var todayURL: URL? {
        URL(string: "\(scheme)://today")
    }

    public enum Route: Sendable, Equatable {
        case today
        case notes(game: GameID, uid: String?)
    }

    public static func parse(_ url: URL) -> Route? {
        guard url.scheme?.lowercased() == scheme else {
            return nil
        }
        switch url.host?.lowercased() {
        case "today":
            return .today
        case "notes":
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let gameRaw = components?.queryItems?.first(where: { $0.name == "game" })?.value ?? ""
            guard let game = GameID(rawValue: gameRaw) else {
                return nil
            }
            let uid = components?.queryItems?.first(where: { $0.name == "uid" })?.value
            return .notes(game: game, uid: uid)
        default:
            return nil
        }
    }
}
