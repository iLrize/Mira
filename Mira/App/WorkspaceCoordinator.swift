import FeatureAccounts
import FeatureCheckin
import FeatureGacha
import FeatureLedger
import FeatureNotes
import Foundation
import MiraDomain
import MiraUI
import Observation

enum MiraRootTab: Hashable {
    case today
    case game
    case settings
}

/// 单一运行环境的工作区协调器：维护 `(sessions, roles, profiles, selectedGame, selectedUID)` 事实源并并发分发给各 Feature ViewModel。
@MainActor
@Observable
final class WorkspaceCoordinator {
    let container: AppContainer

    var selectedTab: MiraRootTab = .today
    var gameHubPath: [GameSection] = []
    var selectedGame: GameID = .genshin
    var selectedUID: String?

    var sessions: [AccountSession] = []
    var roles: [GameRole] = []
    var profiles: [GachaProfile] = []
    var hasBootstrapped = false

    let todayViewModel: TodayViewModel
    let gachaViewModel: GachaWorkspaceViewModel
    let ledgerViewModel: LedgerWorkspaceViewModel
    let notesViewModel: NotesWorkspaceViewModel
    let accountsViewModel: AccountsViewModel
    let notificationSettingsViewModel: NotificationSettingsViewModel

    private var activeRouteTask: Task<Void, Never>?

    init(container: AppContainer) {
        self.container = container
        self.todayViewModel = TodayViewModel(
            queueRunner: container.checkinQueueRunner,
            preferencesStore: container.preferencesStore
        )
        self.gachaViewModel = GachaWorkspaceViewModel(
            sessionStore: container.sessionStore,
            roleStore: container.roleStore,
            configProvider: container.configProvider,
            syncService: container.gachaSyncService,
            archiveService: container.gachaArchiveService
        )
        self.ledgerViewModel = LedgerWorkspaceViewModel(service: container.ledgerService)
        self.notesViewModel = NotesWorkspaceViewModel(
            sessionStore: container.sessionStore,
            roleStore: container.roleStore,
            notesService: container.notesService,
            snapshotCache: container.noteSnapshotCache,
            preferencesStore: container.preferencesStore,
            enablesSystemIntegrations: !container.isDemo
        )
        self.accountsViewModel = AccountsViewModel(
            accountService: container.accountService,
            configProvider: container.configProvider
        )
        self.notificationSettingsViewModel = NotificationSettingsViewModel(
            preferencesStore: container.preferencesStore
        )
        self.gachaViewModel.onProfilesChanged = { [weak self] syncedGame in
            await self?.refreshProfilesAfterGachaMutation(syncedGame: syncedGame)
        }
    }

    // MARK: - 派生只读上下文

    var shouldShowColdStartWelcome: Bool {
        !container.isDemo && hasBootstrapped && sessions.isEmpty
    }

    var profilesForSelectedGame: [GachaProfile] {
        profiles.filter { $0.game == selectedGame }
    }

    var activeProfile: GachaProfile? {
        if let selectedUID, let matched = profilesForSelectedGame.first(where: { $0.uid == selectedUID }) {
            return matched
        }
        return profilesForSelectedGame.first
    }

    var activeRole: GameRole? {
        guard let uid = activeProfile?.uid else {
            return roles.first { $0.game == selectedGame }
        }
        return roles.first { $0.game == selectedGame && $0.uid == uid }
    }

    var primaryDisplayTitle: String {
        DomainDisplayFormatter.primaryRoleTitle(
            for: activeProfile,
            role: activeRole,
            sessions: sessions,
            game: selectedGame
        )
    }

    func switcherItem(for profile: GachaProfile) -> RoleSwitcherItem {
        let matchedRole = roles.first { $0.game == profile.game && $0.uid == profile.uid }
        let matchedSession =
            (matchedRole?.accountID ?? profile.accountID).flatMap { id in
                sessions.first { $0.id == id }
            }
        return DomainDisplayFormatter.roleSwitcherItem(
            profile: profile,
            role: matchedRole,
            session: matchedSession
        )
    }

    // MARK: - 单向协调动作

    /// 冷启动加载一次共享快照并并发分发至全部工作区。
    func bootstrap() async {
        guard !hasBootstrapped else { return }
        await loadSharedSnapshot()
        hasBootstrapped = true
        async let accountsSync: Void = accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        async let todaySync: Void = todayViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        async let workspacesSync: Void = distributeSnapshotToWorkspaces(forceNotesRefresh: false)
        _ = await (accountsSync, todaySync, workspacesSync)
    }

    /// 账号或角色变更后重载一次快照并广播至全部工作区。
    func refreshAfterAccountMutation() async {
        await loadSharedSnapshot()
        async let accountsSync: Void = accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        async let todaySync: Void = todayViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles, force: true)
        async let workspacesSync: Void = distributeSnapshotToWorkspaces(forceNotesRefresh: true)
        _ = await (accountsSync, todaySync, workspacesSync)
    }

    /// 前台恢复时同步跨进程（另一 Target / 快捷指令 / 小组件）产生的最新状态。
    func refreshOnForeground() async {
        guard hasBootstrapped else { return }
        await loadSharedSnapshot()
        async let accountsSync: Void = accountsViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles)
        async let todaySync: Void = todayViewModel.applyWorkspaceSnapshot(sessions: sessions, roles: roles, force: true)
        async let workspacesSync: Void = distributeSnapshotToWorkspaces(forceNotesRefresh: false)
        _ = await (accountsSync, todaySync, workspacesSync)
    }

    /// 抽卡同步或 UIGF 导入后仅重载抽卡档案，不触发便笺与签到网络刷新。
    func refreshProfilesAfterGachaMutation(syncedGame: GameID? = nil) async {
        await loadSharedSnapshot()
        if let syncedGame, syncedGame != selectedGame {
            applySelection(game: syncedGame, uid: nil)
        }
        await gachaViewModel.applyWorkspaceSnapshot(
            sessions: sessions,
            roles: roles,
            profiles: profiles,
            game: selectedGame,
            uid: activeProfile?.uid
        )
    }

    func refreshGameHub() async {
        await loadSharedSnapshot()
        let game = selectedGame
        let uid = activeProfile?.uid
        let role = activeRole
        async let gachaSync: Void = gachaViewModel.applyWorkspaceSnapshot(
            sessions: sessions,
            roles: roles,
            profiles: profiles,
            game: game,
            uid: uid
        )
        async let notesSync: Void = notesViewModel.syncContext(game: game, role: role, forceRefresh: true)
        async let ledgerSync: Void = {
            await ledgerViewModel.syncContext(game: game, role: role)
            await ledgerViewModel.refreshCurrentMonth()
        }()
        _ = await (gachaSync, notesSync, ledgerSync)
    }

    func selectContext(game: GameID, uid: String?, forceNotesRefresh: Bool = false) async {
        activeRouteTask?.cancel()
        applySelection(game: game, uid: uid)
        let resolvedUID = activeProfile?.uid ?? uid
        let resolvedRole = activeRole
        async let gachaSync: Void = gachaViewModel.selectContext(game: game, uid: resolvedUID)
        async let notesSync: Void = notesViewModel.syncContext(
            game: game,
            role: resolvedRole,
            forceRefresh: forceNotesRefresh
        )
        async let ledgerSync: Void = ledgerViewModel.syncContext(game: game, role: resolvedRole)
        _ = await (gachaSync, notesSync, ledgerSync)
    }

    /// 处理小组件深链、通知点击与便笺卡片跳转；新路由自动取消前序在途任务。
    func openRoute(_ route: MiraDeepLink.Route, preselectedRole: GameRole? = nil) {
        activeRouteTask?.cancel()
        switch route {
        case .today:
            selectedTab = .today
            activeRouteTask = Task { [weak self] in
                guard let self else { return }
                async let todayRefresh: Void = self.todayViewModel.reload(force: true)
                async let notesRefresh: Void = self.notesViewModel.reloadAll(forceRefresh: true)
                _ = await (todayRefresh, notesRefresh)
            }
        case .notes(let game, let uid):
            let immediateRole =
                preselectedRole
                ?? roles.first { $0.game == game && (uid == nil || $0.uid == uid) }
                ?? notesViewModel.allNoteRoles.first { $0.game == game && (uid == nil || $0.uid == uid) }
            applySelection(game: game, uid: uid)
            // 先通过封装方法同步落位再切换 Tab，消除冷启动首帧闪烁“未绑定角色”。
            notesViewModel.preselectContext(game: game, role: immediateRole)
            selectedTab = .game
            gameHubPath = [.notes]

            activeRouteTask = Task { [weak self] in
                guard let self else { return }
                if self.profiles.isEmpty {
                    await self.loadSharedSnapshot()
                    guard !Task.isCancelled else { return }
                    self.applySelection(game: game, uid: uid)
                }
                let resolvedRole = self.activeRole ?? immediateRole
                let resolvedUID = self.activeProfile?.uid ?? uid
                async let gachaSync: Void = self.gachaViewModel.applyWorkspaceSnapshot(
                    sessions: self.sessions,
                    roles: self.roles,
                    profiles: self.profiles,
                    game: game,
                    uid: resolvedUID
                )
                async let notesSync: Void = self.notesViewModel.syncContext(
                    game: game,
                    role: resolvedRole,
                    forceRefresh: false
                )
                async let ledgerSync: Void = self.ledgerViewModel.syncContext(game: game, role: resolvedRole)
                _ = await (gachaSync, notesSync, ledgerSync)
            }
        }
    }

    // MARK: - 内部辅助

    private func loadSharedSnapshot() async {
        do {
            sessions = try await container.sessionStore.allSessions()
            roles = try await container.roleStore.allRoles()
            profiles = try await container.gachaArchiveService.loadMergedProfiles(roles: roles)
            selectedUID = activeProfile?.uid
        } catch is CancellationError {
            return
        } catch {
            MiraLog.ui.notice("Failed to load workspace snapshot: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func distributeSnapshotToWorkspaces(forceNotesRefresh: Bool) async {
        let game = selectedGame
        let uid = activeProfile?.uid
        let role = activeRole
        async let gachaSync: Void = gachaViewModel.applyWorkspaceSnapshot(
            sessions: sessions,
            roles: roles,
            profiles: profiles,
            game: game,
            uid: uid
        )
        async let notesSync: Void = {
            await notesViewModel.applyWorkspaceSnapshot(
                sessions: sessions,
                roles: roles,
                forceRefresh: forceNotesRefresh
            )
            await notesViewModel.syncContext(game: game, role: role, forceRefresh: false)
        }()
        async let ledgerSync: Void = ledgerViewModel.syncContext(game: game, role: role)
        _ = await (gachaSync, notesSync, ledgerSync)
    }

    private func applySelection(game: GameID, uid: String?) {
        selectedGame = game
        if let uid, profilesForSelectedGame.isEmpty || profilesForSelectedGame.contains(where: { $0.uid == uid }) {
            selectedUID = uid
        } else {
            selectedUID = profilesForSelectedGame.first?.uid
        }
    }
}
