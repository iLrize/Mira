import FeatureAccounts
import FeatureCheckin
import Foundation
import MiraDomain
import Observation

enum MiraRootTab: Hashable {
    case today
    case settings
}

/// 工作区协调器：统一维护共享账号/角色快照、根 Tab 与深链路由。
@MainActor
@Observable
final class WorkspaceCoordinator {
    let container: AppContainer

    var selectedTab: MiraRootTab = .today
    var sessions: [AccountSession] = []
    var roles: [GameRole] = []
    var hasBootstrapped = false

    let todayViewModel: TodayViewModel
    let accountsViewModel: AccountsViewModel
    let notificationSettingsViewModel: NotificationSettingsViewModel

    private var activeRouteTask: Task<Void, Never>?

    init(container: AppContainer) {
        self.container = container
        self.todayViewModel = TodayViewModel(
            queueRunner: container.checkinQueueRunner,
            preferencesStore: container.preferencesStore
        )
        self.accountsViewModel = AccountsViewModel(
            accountService: container.accountService,
            configProvider: container.configProvider
        )
        self.notificationSettingsViewModel = NotificationSettingsViewModel(
            preferencesStore: container.preferencesStore
        )
    }

    var shouldShowColdStartWelcome: Bool {
        hasBootstrapped && sessions.isEmpty
    }

    func bootstrap() async {
        guard !hasBootstrapped else { return }
        await loadSharedSnapshot()
        hasBootstrapped = true
        async let accountsSync: Void = accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        async let todaySync: Void = todayViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        _ = await (accountsSync, todaySync)
    }

    func refreshAfterAccountMutation() async {
        await loadSharedSnapshot()
        async let accountsSync: Void = accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        async let todaySync: Void = todayViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles, force: true)
        _ = await (accountsSync, todaySync)
    }

    func refreshOnForeground() async {
        guard hasBootstrapped else { return }
        await loadSharedSnapshot()
        async let accountsSync: Void = accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        async let todaySync: Void = todayViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles, force: true)
        _ = await (accountsSync, todaySync)
    }

    func openRoute(_ route: MiraDeepLink.Route) {
        activeRouteTask?.cancel()
        switch route {
        case .today:
            selectedTab = .today
            activeRouteTask = Task { [weak self] in
                guard let self else { return }
                await self.todayViewModel.reload(force: true)
            }
        }
    }

    private func loadSharedSnapshot() async {
        do {
            sessions = try await container.sessionStore.allSessions()
            roles = try await container.roleStore.allRoles()
        } catch is CancellationError {
            return
        } catch {
            MiraLog.ui.notice("Failed to load workspace snapshot: \(error.localizedDescription, privacy: .public)")
        }
    }
}
