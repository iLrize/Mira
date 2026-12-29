import Foundation
import MiraDomain

public struct AppGroupPreferencesStore: AppPreferencesStoring, Sendable {
    public static let shared = AppGroupPreferencesStore()

    private enum Keys {
        static let checkinNotificationMode = "mira.checkinNotificationMode"
        static let widgetSilentCheckinEnabled = "mira.widgetSilentCheckinEnabled"
        static let widgetSilentCheckinLastCompletedDay = "mira.widgetSilentCheckinLastCompletedDay"
        static let widgetSilentCheckinLastAttemptTs = "mira.widgetSilentCheckinLastAttemptTs"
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

    public func widgetSilentCheckinState() -> WidgetSilentCheckinState {
        let store = defaults
        let enabled: Bool =
            if store.object(forKey: Keys.widgetSilentCheckinEnabled) == nil {
                true
            } else {
                store.bool(forKey: Keys.widgetSilentCheckinEnabled)
            }
        return WidgetSilentCheckinState(
            isEnabled: enabled,
            lastCompletedDay: store.string(forKey: Keys.widgetSilentCheckinLastCompletedDay),
            lastAttemptTimestamp: store.double(forKey: Keys.widgetSilentCheckinLastAttemptTs)
        )
    }

    public func setWidgetSilentCheckinEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.widgetSilentCheckinEnabled)
    }

    public func recordWidgetSilentCheckinAttempt(allCompletedToday: Bool, now: Date) {
        let store = defaults
        store.set(now.timeIntervalSince1970, forKey: Keys.widgetSilentCheckinLastAttemptTs)
        if allCompletedToday {
            store.set(MiHoYoClock.shanghaiDateString(for: now), forKey: Keys.widgetSilentCheckinLastCompletedDay)
        }
    }

    public func markCheckinCompletedToday(now: Date) {
        let store = defaults
        store.set(MiHoYoClock.shanghaiDateString(for: now), forKey: Keys.widgetSilentCheckinLastCompletedDay)
        store.set(now.timeIntervalSince1970, forKey: Keys.widgetSilentCheckinLastAttemptTs)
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
