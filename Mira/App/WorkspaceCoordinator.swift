import FeatureAccounts
import Foundation
import MiraDomain
import Observation

/// 应用工作区协调器：维护共享通行证与绑定角色快照并驱动设置页账号状态。
@MainActor
@Observable
final class WorkspaceCoordinator {
    let container: AppContainer

    var sessions: [AccountSession] = []
    var roles: [GameRole] = []
    var hasBootstrapped = false

    let accountsViewModel: AccountsViewModel

    init(container: AppContainer) {
        self.container = container
        self.accountsViewModel = AccountsViewModel(
            accountService: container.accountService,
            configProvider: container.configProvider
        )
    }

    var shouldShowColdStartWelcome: Bool {
        hasBootstrapped && sessions.isEmpty
    }

    func bootstrap() async {
        guard !hasBootstrapped else { return }
        await loadSharedSnapshot()
        hasBootstrapped = true
        await accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
    }

    func refreshAfterAccountMutation() async {
        await loadSharedSnapshot()
        await accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
    }

    func refreshOnForeground() async {
        guard hasBootstrapped else { return }
        await loadSharedSnapshot()
        await accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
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
