import Foundation

/// 跨进程轻量用户偏好存储契约，解耦领域层与 App Group `UserDefaults` 实现。
public protocol AppPreferencesStoring: Sendable {
    func checkinNotificationMode() -> CheckinNotificationMode
    func setCheckinNotificationMode(_ mode: CheckinNotificationMode)

    func noteDisplayPolicy() -> NoteDisplayPolicy
    func saveNoteDisplayPolicy(_ policy: NoteDisplayPolicy)
    func resetNoteDisplayPolicy()

    func isStaminaAlertEnabled() -> Bool
    func setStaminaAlertEnabled(_ enabled: Bool)
    func staminaAlertLeadOption() -> StaminaNotificationLeadOption
    func setStaminaAlertLeadOption(_ option: StaminaNotificationLeadOption)
}
