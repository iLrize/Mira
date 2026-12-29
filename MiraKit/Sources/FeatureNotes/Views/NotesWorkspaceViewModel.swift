import Foundation
import MiraDomain
import MiraUI
import Observation

#if canImport(WidgetKit)
    import WidgetKit
#endif

/// 实时便笺 ViewModel：驱动「今日」摘要条与单游戏详情页，并同步校准体力通知与小组件。
@MainActor
@Observable
public final class NotesWorkspaceViewModel {
    public var selectedGame: GameID = .genshin
    public var activeRole: GameRole?
    public var activeSession: AccountSession?

    public var snapshotsByKey: [String: GameNoteSnapshot] = [:]
    public var loadingKeys: Set<String> = []
    public var errorsByKey: [String: ErrorPresentation] = [:]
    public var isRefreshingAll = false

    private let sessionStore: any SessionStoring
    private let roleStore: any RoleCacheStoring
    private let notesService: any NotesServing
    private let snapshotCache: any NoteSnapshotCaching
    private let preferencesStore: any AppPreferencesStoring
    /// 演示容器与单测置 `false` 以隔离 WidgetKit 重载与本地通知。
    private let enablesSystemIntegrations: Bool

    public var sessions: [AccountSession] = []
    public var allNoteRoles: [GameRole] = []
    public var noteRoles: [GameRole] = []
    public var hiddenRoleKeys: Set<String> = []
    private var contextGeneration: UInt64 = 0

    public init(
        sessionStore: any SessionStoring,
        roleStore: any RoleCacheStoring,
        notesService: any NotesServing,
        snapshotCache: any NoteSnapshotCaching,
        preferencesStore: any AppPreferencesStoring,
        enablesSystemIntegrations: Bool = true
    ) {
        self.sessionStore = sessionStore
        self.roleStore = roleStore
        self.notesService = notesService
        self.snapshotCache = snapshotCache
        self.preferencesStore = preferencesStore
        self.enablesSystemIntegrations = enablesSystemIntegrations
        self.hiddenRoleKeys = preferencesStore.noteDisplayPolicy().hiddenRoleKeys
        self.snapshotsByKey = snapshotCache.loadAll()
    }

    public var activeKey: String? {
        guard let role = activeRole else { return nil }
        return GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)
    }

    public var activeSnapshot: GameNoteSnapshot? {
        guard let key = activeKey else { return nil }
        return snapshotsByKey[key]
    }

    public var isLoadingActive: Bool {
        guard let key = activeKey else { return false }
        return loadingKeys.contains(key)
    }

    public var activeError: ErrorPresentation? {
        guard let key = activeKey else { return nil }
        return errorsByKey[key]
    }

    public func applyWorkspaceSnapshot(
        sessions: [AccountSession],
        roles: [GameRole],
        forceRefresh: Bool = false
    ) async {
        self.sessions = sessions
        rebuildRoleLists(from: roles)

        let validKeys = Set(allNoteRoles.map { GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid) })
        let hadStaleKeys = snapshotsByKey.keys.contains { !validKeys.contains($0) }
        snapshotsByKey = snapshotsByKey.filter { validKeys.contains($0.key) }
        errorsByKey = errorsByKey.filter { validKeys.contains($0.key) }
        if let activeKey, !validKeys.contains(activeKey) {
            activeRole = nil
            activeSession = nil
        }

        for (key, cached) in snapshotCache.loadAll() where validKeys.contains(key) && snapshotsByKey[key] == nil {
            snapshotsByKey[key] = cached
        }

        // 无可见便笺角色（如删除最后一个账号或全部隐藏）时仍须校准通知并重载小组件，清除残留提醒与旧数据。
        if noteRoles.isEmpty {
            if hadStaleKeys || forceRefresh {
                reloadWidgetsIfAvailable()
            }
            await syncStaminaNotifications()
            return
        }

        // 超过 5 分钟的快照视为过期并自动后台拉取；5 分钟内直接复用缓存并刷新体力满额本地通知。
        let shouldFetch =
            forceRefresh
            || noteRoles.contains {
                let key = GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid)
                guard let snap = snapshotsByKey[key] else { return true }
                return Date().timeIntervalSince(snap.fetchedAt) > 300
            }
        if shouldFetch {
            await refreshAllRoles()
            if hadStaleKeys {
                reloadWidgetsIfAvailable()
            }
        } else {
            if hadStaleKeys {
                reloadWidgetsIfAvailable()
            }
            await syncStaminaNotifications()
        }
    }

    public func reloadAll(forceRefresh: Bool = false) async {
        do {
            let loadedSessions = try await sessionStore.allSessions()
            let allRoles = try await roleStore.allRoles()
            await applyWorkspaceSnapshot(sessions: loadedSessions, roles: allRoles, forceRefresh: forceRefresh)
        } catch is CancellationError {
            return
        } catch {
            MiraLog.notes.error("Failed to load note roles: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 路由切 Tab 前同步落位上下文，避免首帧闪烁空态。
    public func preselectContext(game: GameID, role: GameRole?) {
        selectedGame = game
        if let role {
            activeRole = role
            if let matched = sessions.first(where: { $0.id == role.accountID }) {
                activeSession = matched
            }
        }
    }

    public func refreshAllRoles() async {
        guard !noteRoles.isEmpty else { return }
        isRefreshingAll = true
        defer { isRefreshingAll = false }

        let sessionByID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        let rolesByAccount = Dictionary(grouping: noteRoles, by: \.accountID)
        let service = notesService
        let keysToLoad = noteRoles.map { GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid) }
        loadingKeys.formUnion(keysToLoad)
        defer { loadingKeys.subtract(keysToLoad) }

        // 跨账号并发、同账号串行拉取；整批完成后统一重载一次小组件以节省 WidgetKit 配额。
        enum FetchOutcome: Sendable {
            case success(key: String, snapshot: GameNoteSnapshot)
            case failure(key: String, game: GameID, error: ErrorPresentation, message: String)
        }

        let allOutcomes: [FetchOutcome] = await withTaskGroup(of: [FetchOutcome].self) { group in
            for (accountID, accountRoles) in rolesByAccount {
                guard let session = sessionByID[accountID] else { continue }
                group.addTask {
                    var outcomes: [FetchOutcome] = []
                    for role in accountRoles {
                        if Task.isCancelled { break }
                        let key = GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)
                        do {
                            let snapshot = try await service.fetchNote(for: role, session: session)
                            outcomes.append(.success(key: key, snapshot: snapshot))
                        } catch is CancellationError {
                            break
                        } catch {
                            outcomes.append(
                                .failure(
                                    key: key,
                                    game: role.game,
                                    error: ErrorPresentationMapper.map(error),
                                    message: error.localizedDescription
                                )
                            )
                        }
                    }
                    return outcomes
                }
            }
            var collected: [FetchOutcome] = []
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }

        var anyUpdated = false
        for outcome in allOutcomes {
            switch outcome {
            case .success(let key, let snapshot):
                snapshotsByKey[key] = snapshot
                errorsByKey[key] = nil
                anyUpdated = true
            case .failure(let key, let game, let presentation, let message):
                errorsByKey[key] = presentation
                MiraLog.notes.notice(
                    "Note fetch failed game=\(game.rawValue, privacy: .public) err=\(message, privacy: .public)"
                )
            }
        }

        if anyUpdated && enablesSystemIntegrations {
            reloadWidgetsIfAvailable()
        }
        await syncStaminaNotifications()
    }

    public func syncContext(game: GameID, role: GameRole?, forceRefresh: Bool = false) async {
        contextGeneration &+= 1
        let gen = contextGeneration
        selectedGame = game
        activeRole = role
        if let role {
            let resolvedSession: AccountSession?
            if let matched = sessions.first(where: { $0.id == role.accountID }) {
                resolvedSession = matched
            } else {
                resolvedSession = try? await sessionStore.session(id: role.accountID)
            }
            guard gen == contextGeneration else { return }
            activeSession = resolvedSession

            let key = GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)
            let isStale: Bool =
                if let cached = snapshotsByKey[key] {
                    Date().timeIntervalSince(cached.fetchedAt) > 300
                } else {
                    true
                }
            if forceRefresh || isStale, let session = activeSession {
                _ = await fetchSingle(role: role, session: session, syncNotification: true, reloadWidgets: true)
            }
        } else {
            activeSession = nil
        }
    }

    public func refreshActive() async {
        guard let role = activeRole, let session = activeSession else { return }
        _ = await fetchSingle(role: role, session: session, syncNotification: true, reloadWidgets: true)
    }

    public func saveDisplayPreferences(orderedKeys: [String], hiddenKeys: Set<String>) async {
        preferencesStore.saveNoteDisplayPolicy(
            NoteDisplayPolicy(orderedRoleKeys: orderedKeys, hiddenRoleKeys: hiddenKeys)
        )
        rebuildRoleLists(from: allNoteRoles)
        reloadWidgetsIfAvailable()
        await syncStaminaNotifications()
    }

    public func resetDisplayPreferences() async {
        preferencesStore.resetNoteDisplayPolicy()
        rebuildRoleLists(from: allNoteRoles)
        reloadWidgetsIfAvailable()
        await syncStaminaNotifications()
    }

    public func syncStaminaNotifications() async {
        guard enablesSystemIntegrations else { return }
        let visibleKeys = Set(noteRoles.map { GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid) })
        let snapshots = Array(snapshotsByKey.values)
        await StaminaNotificationScheduler.syncAll(
            snapshots: snapshots,
            visibleRoleKeys: visibleKeys,
            preferencesStore: preferencesStore
        )
    }

    public func snapshot(for role: GameRole) -> GameNoteSnapshot? {
        snapshotsByKey[GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)]
    }

    public func session(for role: GameRole) -> AccountSession? {
        sessions.first { $0.id == role.accountID }
    }

    public func roleIdentitySubtitle(for role: GameRole) -> String {
        let sameGameCount = allNoteRoles.filter { $0.game == role.game }.count
        return DomainDisplayFormatter.roleIdentitySubtitle(
            for: role,
            session: session(for: role),
            sameGameCount: sameGameCount
        )
    }

    private func rebuildRoleLists(from roles: [GameRole]) {
        let policy = preferencesStore.noteDisplayPolicy()
        hiddenRoleKeys = policy.hiddenRoleKeys
        allNoteRoles = policy.apply(to: roles, sessions: sessions, includeHidden: true)
        noteRoles = policy.apply(to: roles, sessions: sessions, includeHidden: false)
    }

    @discardableResult
    private func fetchSingle(
        role: GameRole,
        session: AccountSession,
        syncNotification: Bool,
        reloadWidgets: Bool
    ) async -> Bool {
        let key = GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)
        loadingKeys.insert(key)
        defer { loadingKeys.remove(key) }

        do {
            let snapshot = try await notesService.fetchNote(for: role, session: session)
            snapshotsByKey[key] = snapshot
            errorsByKey[key] = nil
            if reloadWidgets && enablesSystemIntegrations {
                reloadWidgetsIfAvailable()
            }
            if syncNotification && enablesSystemIntegrations {
                await StaminaNotificationScheduler.syncSingle(snapshot, preferencesStore: preferencesStore)
            }
            return true
        } catch is CancellationError {
            return false
        } catch {
            errorsByKey[key] = ErrorPresentationMapper.map(error)
            MiraLog.notes.notice(
                "Note fetch failed game=\(role.game.rawValue, privacy: .public) err=\(error.localizedDescription, privacy: .public)"
            )
            return false
        }
    }

    private func reloadWidgetsIfAvailable() {
        guard enablesSystemIntegrations else { return }
        #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
