import FeatureAccounts
import FeatureCheckin
import FeatureNotes
import MiraDomain
import MiraUI
import SwiftUI

/// 应用根视图：绑定当前 `WorkspaceCoordinator`、欢迎页与演示模式顶条。
struct RootNavigationView: View {
    @Bindable var dependencies: AppDependencies

    var body: some View {
        ActiveWorkspaceShell(
            coordinator: dependencies.activeCoordinator,
            startupError: dependencies.isDemoMode ? nil : dependencies.startupError,
            isDemoMode: $dependencies.isDemoMode
        )
        .id(dependencies.isDemoMode)
    }
}

private struct ActiveWorkspaceShell: View {
    @Bindable var coordinator: WorkspaceCoordinator
    let startupError: MiraError?
    @Binding var isDemoMode: Bool

    @State private var reloginSheetRegion: AccountRegion?
    @State private var showingWelcomeAddAccount = false

    private var container: AppContainer { coordinator.container }

    var body: some View {
        // 占位布局，避免覆盖下方导航栏。
        VStack(spacing: 0) {
            if container.isDemo {
                demoModeStatusStrip
            }

            Group {
                if coordinator.shouldShowColdStartWelcome {
                    WelcomeView(
                        startupError: startupError,
                        onAddAccount: { showingWelcomeAddAccount = true },
                        onEnterDemoMode: { isDemoMode = true }
                    )
                } else {
                    mainTabView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onOpenURL { url in
            if let route = MiraDeepLink.parse(url) {
                coordinator.openRoute(route)
            }
        }
        .sheet(item: $reloginSheetRegion) { region in
            AddAccountSheet(
                authService: container.accountAuthService,
                extraAuthFlows: container.extraAuthFlows,
                accountService: container.accountService,
                initialRegion: region
            ) {
                Task { await coordinator.refreshAfterAccountMutation() }
            }
        }
        .sheet(isPresented: $showingWelcomeAddAccount) {
            AddAccountSheet(
                authService: container.accountAuthService,
                extraAuthFlows: container.extraAuthFlows,
                accountService: container.accountService
            ) {
                Task { await coordinator.refreshAfterAccountMutation() }
            }
        }
        .task {
            await coordinator.bootstrap()
        }
    }

    private var demoModeStatusStrip: some View {
        VStack(spacing: 0) {
            HStack(spacing: MiraSpacing.xSmall) {
                Image(systemName: "flask")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MiraSemanticColor.accent)
                Text(.demoBannerActive)
                    .font(.caption.weight(.medium))
                Spacer()
                Button(.demoBannerExit) {
                    isDemoMode = false
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, MiraSpacing.medium)
            .padding(.vertical, 6)
            .background(MiraSurface.elevated)
            Divider().overlay(MiraSurface.hairline)
        }
    }

    private var mainTabView: some View {
        TabView(selection: $coordinator.selectedTab) {
            Tab(String(localized: .tabToday), systemImage: "checkmark.circle", value: MiraRootTab.today) {
                TodayView(
                    viewModel: coordinator.todayViewModel,
                    onReloginRequested: { region in
                        reloginSheetRegion = region
                    },
                    onRefreshAccessory: {
                        await coordinator.notesViewModel.reloadAll(forceRefresh: true)
                    },
                    headerAccessory: {
                        TodayNotesStripView(viewModel: coordinator.notesViewModel) { role in
                            coordinator.openRoute(.notes(game: role.game, uid: role.uid), preselectedRole: role)
                        }
                    }
                )
            }

            Tab(String(localized: .tabGames), systemImage: "sparkles", value: MiraRootTab.game) {
                GameWorkspaceHubView(coordinator: coordinator)
            }

            Tab(String(localized: .tabSettings), systemImage: "gearshape", value: MiraRootTab.settings) {
                SettingsRootView(
                    accountsViewModel: coordinator.accountsViewModel,
                    notificationViewModel: coordinator.notificationSettingsViewModel,
                    authService: container.accountAuthService,
                    extraAuthFlows: container.extraAuthFlows,
                    accountService: container.accountService,
                    buildVariantName: container.buildVariantName,
                    isDemoMode: $isDemoMode,
                    onAccountsChanged: {
                        Task { await coordinator.refreshAfterAccountMutation() }
                    },
                    onStaminaAlertChanged: {
                        await coordinator.notesViewModel.syncStaminaNotifications()
                    }
                )
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
