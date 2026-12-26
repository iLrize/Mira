import FeatureAccounts
import MiraDomain
import MiraUI
import SwiftUI

/// 应用根视图：绑定 `WorkspaceCoordinator`，在 0 账号时展示欢迎页，登录后进入设置与账号管理页。
struct RootNavigationView: View {
    @Bindable var dependencies: AppDependencies

    var body: some View {
        ActiveWorkspaceShell(
            coordinator: dependencies.activeCoordinator,
            startupError: dependencies.startupError
        )
    }
}

private struct ActiveWorkspaceShell: View {
    @Bindable var coordinator: WorkspaceCoordinator
    let startupError: MiraError?

    @State private var showingWelcomeAddAccount = false

    private var container: AppContainer { coordinator.container }

    var body: some View {
        Group {
            if coordinator.shouldShowColdStartWelcome {
                WelcomeView(
                    startupError: startupError,
                    onAddAccount: { showingWelcomeAddAccount = true }
                )
            } else {
                SettingsRootView(
                    accountsViewModel: coordinator.accountsViewModel,
                    authService: container.accountAuthService,
                    extraAuthFlows: container.extraAuthFlows,
                    accountService: container.accountService,
                    buildVariantName: container.buildVariantName,
                    onAccountsChanged: {
                        Task { await coordinator.refreshAfterAccountMutation() }
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
}
