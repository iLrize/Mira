import FeatureAccounts
import Foundation
import MiraDomain
import MiraUI
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

/// 「设置」Tab 根视图，组合账号管理、通知与自动化、诊断日志及关于信息。
struct SettingsRootView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @Bindable var accountsViewModel: AccountsViewModel
    @Bindable var notificationViewModel: NotificationSettingsViewModel
    let authService: AccountAuthService
    let extraAuthFlows: [any AuthFlowPresenting]
    let accountService: AccountService
    let buildVariantName: String
    @Binding var isDemoMode: Bool
    let onAccountsChanged: @MainActor () -> Void
    let onStaminaAlertChanged: @MainActor () async -> Void

    @State private var showingAddAccount = false

    var body: some View {
        NavigationStack {
            Form {
                accountsSection
                notificationsSection
                advancedSection
                aboutSection
            }
            .miraCompactTabTitle(String(localized: .tabSettings))
            .toolbar {
                if !isDemoMode {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showingAddAccount = true
                        } label: {
                            Label(.settingsAccountsAdd, systemImage: "plus")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAddAccount) {
                AddAccountSheet(
                    authService: authService,
                    extraAuthFlows: extraAuthFlows,
                    accountService: accountService
                ) {
                    onAccountsChanged()
                }
            }
            .task {
                await accountsViewModel.reload()
                await notificationViewModel.reload()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task { await notificationViewModel.refreshNotificationStatus() }
                }
            }
        }
    }

    private var accountsSection: some View {
        Section(.settingsAccountsHeader) {
            if accountsViewModel.sessions.isEmpty {
                Button(.welcomeAddFirstAccount) {
                    showingAddAccount = true
                }
            } else {
                ForEach(accountsViewModel.sessions) { session in
                    NavigationLink {
                        AccountDetailView(
                            session: session,
                            roles: accountsViewModel.rolesByAccount[session.id] ?? [],
                            templates: accountsViewModel.templates,
                            authService: authService,
                            accountService: accountService,
                            onRefreshRoles: {
                                await accountsViewModel.refreshRoles(for: session.id)
                                onAccountsChanged()
                            },
                            onUpdateAlias: { alias in
                                await accountsViewModel.updateAlias(alias, for: session.id)
                                onAccountsChanged()
                            },
                            onReissueFingerprint: {
                                await accountsViewModel.reissueFingerprint(for: session.id)
                                onAccountsChanged()
                            },
                            onApplyTemplate: { template in
                                await accountsViewModel.applyTemplate(template, to: session.id)
                                onAccountsChanged()
                            },
                            onRemoveAccount: {
                                await accountsViewModel.removeAccount(id: session.id)
                                onAccountsChanged()
                            },
                            onUpgraded: {
                                onAccountsChanged()
                            }
                        )
                    } label: {
                        accountRow(session)
                    }
                }
            }
        }
    }

    private var notificationsSection: some View {
        Section(.notificationsTitle) {
            NavigationLink {
                NotificationSettingsView(
                    buildVariantName: buildVariantName,
                    notificationMode: notificationViewModel.notificationMode,
                    widgetSilentCheckinEnabled: notificationViewModel.widgetSilentCheckinEnabled,
                    staminaAlertEnabled: notificationViewModel.staminaAlertEnabled,
                    staminaAlertLeadOption: notificationViewModel.staminaAlertLeadOption,
                    notificationAuthStatus: notificationViewModel.notificationAuthStatus,
                    notificationFeedback: notificationViewModel.notificationFeedback,
                    onSelectMode: { nextMode in
                        await notificationViewModel.updateNotificationMode(nextMode)
                    },
                    onToggleWidgetSilentCheckin: { enabled in
                        notificationViewModel.updateWidgetSilentCheckinEnabled(enabled)
                    },
                    onToggleStaminaAlert: { enabled in
                        await notificationViewModel.updateStaminaAlertEnabled(enabled)
                        await onStaminaAlertChanged()
                    },
                    onSelectStaminaLeadOption: { option in
                        notificationViewModel.updateStaminaAlertLeadOption(option)
                        await onStaminaAlertChanged()
                    },
                    onRequestPermission: {
                        await notificationViewModel.requestNotificationAuthorization()
                    },
                    onOpenSystemSettings: {
                        openSystemNotificationSettings()
                    },
                    onSendTestNotification: {
                        await notificationViewModel.sendTestNotification(appDisplayName: buildVariantName)
                    }
                )
            } label: {
                LabeledContent(
                    String(localized: .settingsAutomationTitle),
                    value: notificationViewModel.statusSummaryText
                )
            }
        }
    }

    private var advancedSection: some View {
        Section(.settingsAdvancedHeader) {
            NavigationLink {
                DeviceTemplatesView(
                    templates: accountsViewModel.templates,
                    onSaveTemplate: { template in
                        await accountsViewModel.saveCustomTemplate(template)
                    },
                    onDeleteTemplate: { templateID in
                        await accountsViewModel.deleteCustomTemplate(id: templateID)
                    }
                )
            } label: {
                LabeledContent(
                    String(localized: .settingsDeviceTemplates),
                    value: String(localized: .settingsDeviceTemplatesCount(accountsViewModel.templates.count))
                )
            }

            NavigationLink(String(localized: .settingsDiagnostics)) {
                DiagnosticsView(configVersion: accountsViewModel.configVersion)
            }

            Toggle(.settingsDemoMode, isOn: $isDemoMode)
        }
    }

    private var aboutSection: some View {
        Section(.settingsAboutHeader) {
            LabeledContent(String(localized: .settingsAboutVersion), value: appVersionSummary)
                .miraMonospacedMetric()
        }
    }

    private var appVersionSummary: String {
        let info = Bundle.main.infoDictionary
        let shortVersion = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let buildNumber = info?["CFBundleVersion"] as? String ?? "1"
        let variantSuffix = buildVariantName == "Mira" ? "" : " · Direct"
        return "\(shortVersion) (\(buildNumber))\(variantSuffix)"
    }

    private func openSystemNotificationSettings() {
        #if canImport(UIKit)
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                openURL(url)
            }
        #endif
    }

    private func accountRow(_ session: AccountSession) -> some View {
        let roleCount = accountsViewModel.rolesByAccount[session.id]?.count ?? 0
        let tierText =
            session.credentialTier == .fullSToken
            ? String(localized: .settingsTierFull) : String(localized: .settingsTierWeb)
        let regionTag = DomainDisplayFormatter.regionName(session.region)
        let extraRegion = session.regionContext.osPassportRegion.map { " · \($0.rawValue)" } ?? ""

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: MiraSpacing.xSmall) {
                StatusBadge(regionTag, tone: session.region == .cn ? .accent : .neutral)
                Text(session.effectiveDisplayName)
                    .font(.body.weight(.medium))
            }
            Text(.settingsAccountSubtitle(tierText, extraRegion, roleCount))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
