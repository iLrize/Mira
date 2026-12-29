import Foundation

/// 跨进程轻量用户偏好存储契约，解耦领域层与 App Group `UserDefaults` 实现。
public protocol AppPreferencesStoring: Sendable {
    func checkinNotificationMode() -> CheckinNotificationMode
    func setCheckinNotificationMode(_ mode: CheckinNotificationMode)

    func widgetSilentCheckinState() -> WidgetSilentCheckinState
    func setWidgetSilentCheckinEnabled(_ enabled: Bool)
    func recordWidgetSilentCheckinAttempt(allCompletedToday: Bool, now: Date)
    func markCheckinCompletedToday(now: Date)

    func noteDisplayPolicy() -> NoteDisplayPolicy
    func saveNoteDisplayPolicy(_ policy: NoteDisplayPolicy)
    func resetNoteDisplayPolicy()

    func isStaminaAlertEnabled() -> Bool
    func setStaminaAlertEnabled(_ enabled: Bool)
    func staminaAlertLeadOption() -> StaminaNotificationLeadOption
    func setStaminaAlertLeadOption(_ option: StaminaNotificationLeadOption)
}

extension AppPreferencesStoring {
    public func recordWidgetSilentCheckinAttempt(allCompletedToday: Bool) {
        recordWidgetSilentCheckinAttempt(allCompletedToday: allCompletedToday, now: Date())
    }

    public func markCheckinCompletedToday() {
        markCheckinCompletedToday(now: Date())
    }
}
