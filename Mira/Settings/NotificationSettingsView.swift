import MiraDomain
import MiraUI
import SwiftUI
import UserNotifications

struct NotificationSettingsView: View {
    let buildVariantName: String
    let notificationMode: CheckinNotificationMode
    let notificationAuthStatus: UNAuthorizationStatus
    let notificationFeedback: String?
    let onSelectMode: @MainActor (CheckinNotificationMode) async -> Void
    let onRequestPermission: @MainActor () async -> Void
    let onOpenSystemSettings: @MainActor () -> Void
    let onSendTestNotification: @MainActor () async -> Void

    init(
        buildVariantName: String = "Mira",
        notificationMode: CheckinNotificationMode = .all,
        notificationAuthStatus: UNAuthorizationStatus = .notDetermined,
        notificationFeedback: String? = nil,
        onSelectMode: @escaping @MainActor (CheckinNotificationMode) async -> Void = { _ in },
        onRequestPermission: @escaping @MainActor () async -> Void = {},
        onOpenSystemSettings: @escaping @MainActor () -> Void = {},
        onSendTestNotification: @escaping @MainActor () async -> Void = {}
    ) {
        self.buildVariantName = buildVariantName
        self.notificationMode = notificationMode
        self.notificationAuthStatus = notificationAuthStatus
        self.notificationFeedback = notificationFeedback
        self.onSelectMode = onSelectMode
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

                if notificationMode != .off {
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
