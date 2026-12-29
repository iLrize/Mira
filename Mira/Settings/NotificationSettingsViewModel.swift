import Foundation
import MiraDomain
import MiraUI
import Observation
import UserNotifications

/// 通知与自动化设置 ViewModel（权限、签到通知策略、体力满额提醒与小组件静默签到）。
@MainActor
@Observable
final class NotificationSettingsViewModel {
    var notificationMode: CheckinNotificationMode
    var widgetSilentCheckinEnabled: Bool
    var staminaAlertEnabled: Bool
    var staminaAlertLeadOption: StaminaNotificationLeadOption
    var notificationAuthStatus: UNAuthorizationStatus = .notDetermined
    var notificationFeedback: String?

    var statusSummaryText: String {
        let anyEnabled = notificationMode != .off || staminaAlertEnabled
        if !anyEnabled {
            return String(localized: .settingsStatusOff)
        }
        switch notificationAuthStatus {
        case .denied, .notDetermined:
            return String(localized: .settingsStatusPermissionOff)
        case .provisional:
            return String(localized: .notificationsPermissionQuiet)
        case .authorized:
            if staminaAlertEnabled && notificationMode != .off {
                return String(localized: .settingsStatusCheckinAndStamina)
            }
            if staminaAlertEnabled {
                return String(localized: .settingsStatusStaminaOnly)
            }
            return notificationMode == .all
                ? String(localized: .settingsStatusCheckinAll) : String(localized: .settingsStatusIssuesOnly)
        default:
            return String(localized: .notificationsPermissionEnabled)
        }
    }

    private let preferencesStore: any AppPreferencesStoring

    init(preferencesStore: any AppPreferencesStoring) {
        self.preferencesStore = preferencesStore
        self.notificationMode = preferencesStore.checkinNotificationMode()
        self.widgetSilentCheckinEnabled = preferencesStore.widgetSilentCheckinState().isEnabled
        self.staminaAlertEnabled = preferencesStore.isStaminaAlertEnabled()
        self.staminaAlertLeadOption = preferencesStore.staminaAlertLeadOption()
    }

    func reload() async {
        notificationMode = preferencesStore.checkinNotificationMode()
        widgetSilentCheckinEnabled = preferencesStore.widgetSilentCheckinState().isEnabled
        staminaAlertEnabled = preferencesStore.isStaminaAlertEnabled()
        staminaAlertLeadOption = preferencesStore.staminaAlertLeadOption()
        await refreshNotificationStatus()
    }

    func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationAuthStatus = settings.authorizationStatus
    }

    func requestNotificationAuthorization() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge]
            )
            await refreshNotificationStatus()
            notificationFeedback = granted ? nil : String(localized: .notificationsErrorDenied)
        } catch {
            MiraLog.intents.error(
                "Failed to request notification authorization: \(error.localizedDescription, privacy: .public)"
            )
            notificationFeedback = String(localized: .notificationsErrorRequestFailed)
        }
    }

    func updateWidgetSilentCheckinEnabled(_ enabled: Bool) {
        widgetSilentCheckinEnabled = enabled
        preferencesStore.setWidgetSilentCheckinEnabled(enabled)
    }

    func updateStaminaAlertEnabled(_ enabled: Bool) async {
        staminaAlertEnabled = enabled
        notificationFeedback = nil
        preferencesStore.setStaminaAlertEnabled(enabled)
        if enabled {
            await refreshNotificationStatus()
            if notificationAuthStatus == .notDetermined || notificationAuthStatus == .provisional {
                await requestNotificationAuthorization()
            }
        }
    }

    func updateStaminaAlertLeadOption(_ option: StaminaNotificationLeadOption) {
        staminaAlertLeadOption = option
        preferencesStore.setStaminaAlertLeadOption(option)
    }

    func updateNotificationMode(_ mode: CheckinNotificationMode) async {
        notificationMode = mode
        notificationFeedback = nil
        preferencesStore.setCheckinNotificationMode(mode)
        if mode != .off {
            await refreshNotificationStatus()
            if notificationAuthStatus == .notDetermined || notificationAuthStatus == .provisional {
                await requestNotificationAuthorization()
            }
        }
    }

    func sendTestNotification(appDisplayName: String) async {
        await refreshNotificationStatus()
        if notificationAuthStatus == .notDetermined || notificationAuthStatus == .provisional {
            await requestNotificationAuthorization()
        }
        guard notificationAuthStatus == .authorized else {
            notificationFeedback = String(localized: .notificationsErrorEnableBeforeTest)
            return
        }

        let content = UNMutableNotificationContent()
        content.title = String(localized: .notificationsTestTitle)
        content.body = String(localized: .notificationsTestBody(appDisplayName))
        content.sound = .default
        content.categoryIdentifier = CheckinNotificationConstants.categoryID
        content.userInfo = [
            CheckinNotificationConstants.targetTabKey: CheckinNotificationConstants.targetTabTodayValue
        ]

        let request = UNNotificationRequest(
            identifier: "mira.checkin.test.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
            notificationFeedback = nil
            MiraLog.intents.info("Posted native test checkin notification")
        } catch {
            MiraLog.intents.error(
                "Failed to post test checkin notification: \(error.localizedDescription, privacy: .public)"
            )
            notificationFeedback = String(localized: .notificationsErrorTestFailed)
        }
    }
}
