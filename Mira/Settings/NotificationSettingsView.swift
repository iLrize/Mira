import MiraDomain
import MiraUI
import SwiftUI
import UserNotifications

struct NotificationSettingsView: View {
    let buildVariantName: String
    let notificationMode: CheckinNotificationMode
    let widgetSilentCheckinEnabled: Bool
    let staminaAlertEnabled: Bool
    let staminaAlertLeadOption: StaminaNotificationLeadOption
    let notificationAuthStatus: UNAuthorizationStatus
    let notificationFeedback: String?
    let onSelectMode: @MainActor (CheckinNotificationMode) async -> Void
    let onToggleWidgetSilentCheckin: @MainActor (Bool) -> Void
    let onToggleStaminaAlert: @MainActor (Bool) async -> Void
    let onSelectStaminaLeadOption: @MainActor (StaminaNotificationLeadOption) async -> Void
    let onRequestPermission: @MainActor () async -> Void
    let onOpenSystemSettings: @MainActor () -> Void
    let onSendTestNotification: @MainActor () async -> Void

    init(
        buildVariantName: String = "Mira",
        notificationMode: CheckinNotificationMode = .all,
        widgetSilentCheckinEnabled: Bool = true,
        staminaAlertEnabled: Bool = false,
        staminaAlertLeadOption: StaminaNotificationLeadOption = .oneHourBefore,
        notificationAuthStatus: UNAuthorizationStatus = .notDetermined,
        notificationFeedback: String? = nil,
        onSelectMode: @escaping @MainActor (CheckinNotificationMode) async -> Void = { _ in },
        onToggleWidgetSilentCheckin: @escaping @MainActor (Bool) -> Void = { _ in },
        onToggleStaminaAlert: @escaping @MainActor (Bool) async -> Void = { _ in },
        onSelectStaminaLeadOption: @escaping @MainActor (StaminaNotificationLeadOption) async -> Void = { _ in },
        onRequestPermission: @escaping @MainActor () async -> Void = {},
        onOpenSystemSettings: @escaping @MainActor () -> Void = {},
        onSendTestNotification: @escaping @MainActor () async -> Void = {}
    ) {
        self.buildVariantName = buildVariantName
        self.notificationMode = notificationMode
        self.widgetSilentCheckinEnabled = widgetSilentCheckinEnabled
        self.staminaAlertEnabled = staminaAlertEnabled
        self.staminaAlertLeadOption = staminaAlertLeadOption
        self.notificationAuthStatus = notificationAuthStatus
        self.notificationFeedback = notificationFeedback
        self.onSelectMode = onSelectMode
        self.onToggleWidgetSilentCheckin = onToggleWidgetSilentCheckin
        self.onToggleStaminaAlert = onToggleStaminaAlert
        self.onSelectStaminaLeadOption = onSelectStaminaLeadOption
        self.onRequestPermission = onRequestPermission
        self.onOpenSystemSettings = onOpenSystemSettings
        self.onSendTestNotification = onSendTestNotification
    }

    public var body: some View {
        Form {
            Section {
                Picker(.notificationsCheckinMode, selection: modeBinding) {
                    ForEach(CheckinNotificationMode.allCases) { mode in
                        Text(DomainDisplayFormatter.checkinNotificationMode(mode)).tag(mode)
                    }
                }

                LabeledContent(String(localized: .notificationsPermissionLabel)) {
                    permissionStatusBadge
                }

                if notificationMode != .off || staminaAlertEnabled {
                    permissionActionRow
                }

                if let notificationFeedback {
                    Text(notificationFeedback)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(.notificationsSectionHeader)
            }

            Section {
                Toggle(.notificationsStaminaToggle, isOn: staminaAlertBinding)

                if staminaAlertEnabled {
                    Picker(.notificationsStaminaTiming, selection: staminaLeadBinding) {
                        ForEach(StaminaNotificationLeadOption.allCases) { option in
                            Text(DomainDisplayFormatter.staminaLeadOption(option)).tag(option)
                        }
                    }
                }
            } header: {
                Text(.notificationsStaminaHeader)
            } footer: {
                Text(.notificationsStaminaFooter)
            }

            Section {
                Toggle(.notificationsWidgetSilentCheckin, isOn: widgetSilentCheckinBinding)
            } header: {
                Text(.notificationsWidgetHeader)
            } footer: {
                Text(.notificationsWidgetFooter)
            }

            Section {
                stepRow(index: 1, text: String(localized: .notificationsShortcutsStep1))
                stepRow(index: 2, text: String(localized: .notificationsShortcutsStep2))
                stepRow(index: 3, text: String(localized: .notificationsShortcutsStep3(buildVariantName)))
            } header: {
                Text(.notificationsShortcutsHeader)
            } footer: {
                Text(.notificationsShortcutsFooter)
            }
        }
        .navigationTitle(.notificationsTitle)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var modeBinding: Binding<CheckinNotificationMode> {
        Binding(
            get: { notificationMode },
            set: { nextMode in
                Task { await onSelectMode(nextMode) }
            }
        )
    }

    private var widgetSilentCheckinBinding: Binding<Bool> {
        Binding(
            get: { widgetSilentCheckinEnabled },
            set: { next in
                onToggleWidgetSilentCheckin(next)
            }
        )
    }

    private var staminaAlertBinding: Binding<Bool> {
        Binding(
            get: { staminaAlertEnabled },
            set: { next in
                Task { await onToggleStaminaAlert(next) }
            }
        )
    }

    private var staminaLeadBinding: Binding<StaminaNotificationLeadOption> {
        Binding(
            get: { staminaAlertLeadOption },
            set: { next in
                Task { await onSelectStaminaLeadOption(next) }
            }
        )
    }

    private func stepRow(index: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: MiraSpacing.xSmall) {
            Text(verbatim: "\(index).")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .miraMonospacedMetric()
                .frame(width: 18, alignment: .leading)
            Text(text)
                .font(.subheadline)
        }
    }

    @ViewBuilder
    private var permissionStatusBadge: some View {
        switch notificationAuthStatus {
        case .authorized:
            StatusBadge(String(localized: .notificationsPermissionEnabled), tone: .success)
        case .provisional:
            StatusBadge(String(localized: .notificationsPermissionQuiet), tone: .warning)
        case .denied:
            StatusBadge(String(localized: .settingsStatusOff), tone: .error)
        case .notDetermined:
            StatusBadge(String(localized: .notificationsPermissionDenied), tone: .warning)
        default:
            StatusBadge(String(localized: .notificationsPermissionUnknown), tone: .neutral)
        }
    }

    @ViewBuilder
    private var permissionActionRow: some View {
        switch notificationAuthStatus {
        case .notDetermined:
            Button(.notificationsActionRequest) {
                Task { await onRequestPermission() }
            }
        case .provisional:
            Button(.notificationsActionEnableBanners) {
                Task { await onRequestPermission() }
            }
        case .denied:
            Button(.notificationsActionOpenSettings) {
                onOpenSystemSettings()
            }
        case .authorized:
            Button(.notificationsActionSendTest) {
                Task { await onSendTestNotification() }
            }
        default:
            Button(.notificationsActionCheckSettings) {
                onOpenSystemSettings()
            }
        }
    }
}
