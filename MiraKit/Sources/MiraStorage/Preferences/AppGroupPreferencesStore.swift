import Foundation
import MiraDomain

/// 基于 App Group `UserDefaults` 的跨进程偏好存储实现。
public struct AppGroupPreferencesStore: AppPreferencesStoring, Sendable {
    public static let shared = AppGroupPreferencesStore()

    private enum Keys {
        static let checkinNotificationMode = "mira.checkinNotificationMode"
    }

    private let suiteName: String

    public init(suiteName: String = MiraAppIdentifiers.appGroupID) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    public func checkinNotificationMode() -> CheckinNotificationMode {
        guard let raw = defaults.string(forKey: Keys.checkinNotificationMode),
            let mode = CheckinNotificationMode(rawValue: raw)
        else {
            return .all
        }
        return mode
    }

    public func setCheckinNotificationMode(_ mode: CheckinNotificationMode) {
        defaults.set(mode.rawValue, forKey: Keys.checkinNotificationMode)
    }
}
