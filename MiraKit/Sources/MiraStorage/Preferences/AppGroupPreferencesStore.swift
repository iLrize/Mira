import Foundation
import MiraDomain

/// 基于 App Group `UserDefaults` 的跨进程偏好存储实现。
public struct AppGroupPreferencesStore: AppPreferencesStoring, Sendable {
    public static let shared = AppGroupPreferencesStore()

    private enum Keys {
        static let checkinNotificationMode = "mira.checkinNotificationMode"
        static let noteOrderedRoleKeys = "mira.notes.orderedRoleKeys"
        static let noteHiddenRoleKeys = "mira.notes.hiddenRoleKeys"
        static let staminaAlertEnabled = "mira.notes.staminaAlertEnabled"
        static let staminaAlertLeadMinutes = "mira.notes.staminaAlertLeadMinutes"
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

    public func noteDisplayPolicy() -> NoteDisplayPolicy {
        let store = defaults
        let ordered = store.stringArray(forKey: Keys.noteOrderedRoleKeys) ?? []
        let hidden = Set(store.stringArray(forKey: Keys.noteHiddenRoleKeys) ?? [])
        return NoteDisplayPolicy(orderedRoleKeys: ordered, hiddenRoleKeys: hidden)
    }

    public func saveNoteDisplayPolicy(_ policy: NoteDisplayPolicy) {
        let store = defaults
        store.set(policy.orderedRoleKeys, forKey: Keys.noteOrderedRoleKeys)
        store.set(Array(policy.hiddenRoleKeys).sorted(), forKey: Keys.noteHiddenRoleKeys)
    }

    public func resetNoteDisplayPolicy() {
        let store = defaults
        store.removeObject(forKey: Keys.noteOrderedRoleKeys)
        store.removeObject(forKey: Keys.noteHiddenRoleKeys)
    }

    public func isStaminaAlertEnabled() -> Bool {
        defaults.bool(forKey: Keys.staminaAlertEnabled)
    }

    public func setStaminaAlertEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.staminaAlertEnabled)
    }

    public func staminaAlertLeadOption() -> StaminaNotificationLeadOption {
        let store = defaults
        guard store.object(forKey: Keys.staminaAlertLeadMinutes) != nil else {
            return .oneHourBefore
        }
        return StaminaNotificationLeadOption(rawValue: store.integer(forKey: Keys.staminaAlertLeadMinutes))
            ?? .oneHourBefore
    }

    public func setStaminaAlertLeadOption(_ option: StaminaNotificationLeadOption) {
        defaults.set(option.rawValue, forKey: Keys.staminaAlertLeadMinutes)
    }
}
