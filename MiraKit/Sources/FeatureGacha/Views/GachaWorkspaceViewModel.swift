import Foundation
import MiraDomain
import MiraUI
import Observation

public nonisolated struct GachaPoolStripItem: Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let currentPity: Int
    public let hardPity: Int
    public let softPityStart: Int
    public let totalPulls: Int
    public let isGuaranteed: Bool?
    public let isPrimary: Bool
}

public nonisolated struct GachaHubDigest: Sendable, Equatable {
    public let totalPulls: Int
    public let topCount: Int
    public let topLabel: String
    public let featuredPools: [GachaPoolStripItem]
    public let latestTopItemName: String?
    public let latestTopItemCost: Int?
    public let latestTopItemDate: String?
    public let lastSyncedAt: Date?
}

@MainActor
@Observable
public final class GachaWorkspaceViewModel {
    public var selectedGame: GameID = .genshin
    public var selectedUID: String?
    public var profiles: [GachaProfile] = []
    public var sessions: [AccountSession] = []
    public var roles: [GameRole] = []

    // 各游戏独立分段选择与全卡池缓存结果，切池时 O(1) 命中内存，零重复查库与重算。
    public var genshinPool: GenshinPool = .character
    private var genshinSummaries: [GenshinPool: GenshinPoolSummary] = [:]

    public var starRailPool: StarRailPool = .character
    private var starRailSummaries: [StarRailPool: StarRailPoolSummary] = [:]

    public var zzzPool: ZZZPool = .exclusive
    private var zzzSummaries: [ZZZPool: ZZZPoolSummary] = [:]

    public var genshinSummary: GenshinPoolSummary? { genshinSummaries[genshinPool] }
    public var starRailSummary: StarRailPoolSummary? { starRailSummaries[starRailPool] }
    public var zzzSummary: ZZZPoolSummary? { zzzSummaries[zzzPool] }

    public var poolStripItems: [GachaPoolStripItem] = []
    public var hubDigest: GachaHubDigest?

    public var syncProgress: GachaSyncProgress?
    public var isSyncing = false
    public var errorPresentation: ErrorPresentation?
    public var importResultNotice: String?
    public var showingSyncSheet = false
    public var showingImporter = false

    public var onProfilesChanged: (@MainActor (_ syncedGame: GameID?) async -> Void)?

    private var activeSyncTask: Task<Void, Never>?
    private var syncGeneration: UInt64 = 0
    private var analysisGeneration: UInt64 = 0

    private let sessionStore: any SessionStoring
    private let roleStore: any RoleCacheStoring
    private let configProvider: any ProtocolConfigProviding
    private let syncService: GachaSyncService
    private let archiveService: GachaArchiveService

    public init(
        sessionStore: any SessionStoring,
        roleStore: any RoleCacheStoring,
        configProvider: any ProtocolConfigProviding,
        syncService: GachaSyncService,
        archiveService: GachaArchiveService
    ) {
        self.sessionStore = sessionStore
        self.roleStore = roleStore
        self.configProvider = configProvider
        self.syncService = syncService
        self.archiveService = archiveService
    }

    public var profilesForSelectedGame: [GachaProfile] {
        profiles.filter { $0.game == selectedGame }
    }

    public var currentProfile: GachaProfile? {
        if let selectedUID, let matched = profilesForSelectedGame.first(where: { $0.uid == selectedUID }) {
            return matched
        }
        return profilesForSelectedGame.first
    }

    public var associatedSessionForCurrentUID: AccountSession? {
        if let accountID = currentProfile?.accountID {
            return sessions.first { $0.id == accountID }
        }
        if let role = associatedRoleForCurrentUID {
            return sessions.first { $0.id == role.accountID }
        }
        return nil
    }

    public var associatedRoleForCurrentUID: GameRole? {
        guard let uid = currentProfile?.uid else {
            return roles.first { $0.game == selectedGame }
        }
        return roles.first { $0.game == selectedGame && $0.uid == uid }
    }

    public func switcherItem(for profile: GachaProfile) -> RoleSwitcherItem {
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

    public func primaryDisplayTitle(for profile: GachaProfile?, role: GameRole?, game: GameID) -> String {
        DomainDisplayFormatter.primaryRoleTitle(for: profile, role: role, sessions: sessions, game: game)
    }

    public func applyWorkspaceSnapshot(
        sessions: [AccountSession],
        roles: [GameRole],
        profiles: [GachaProfile],
        game: GameID,
        uid: String?
    ) async {
        self.sessions = sessions
        self.roles = roles
        self.profiles = profiles
        selectedGame = game
        if let uid, profilesForSelectedGame.contains(where: { $0.uid == uid }) {
            selectedUID = uid
        } else {
            selectedUID = profilesForSelectedGame.first?.uid
        }
        await refreshAnalysis()
    }

    public func reload() async {
        do {
            sessions = try await sessionStore.allSessions()
            roles = try await roleStore.allRoles()
            profiles = try await archiveService.loadMergedProfiles(roles: roles)

            if currentProfile == nil {
                selectedUID = profilesForSelectedGame.first?.uid
            } else {
                selectedUID = currentProfile?.uid
            }
            await refreshAnalysis()
            errorPresentation = nil
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func selectContext(game: GameID, uid: String?) async {
        selectedGame = game
        errorPresentation = nil
        importResultNotice = nil
        if let uid, profilesForSelectedGame.contains(where: { $0.uid == uid }) {
            selectedUID = uid
        } else {
            selectedUID = profilesForSelectedGame.first?.uid
        }
        await refreshAnalysis()
    }

    public func ensureCurrentPoolAnalyzed() async {
        switch selectedGame {
        case .genshin where !genshinSummaries.isEmpty: return
        case .starRail where !starRailSummaries.isEmpty: return
        case .zzz where !zzzSummaries.isEmpty: return
        default: await refreshAnalysis()
        }
    }

    public func refreshAnalysis() async {
        analysisGeneration &+= 1
        let gen = analysisGeneration
        let targetGame = selectedGame
        let catalog = await configProvider.standardPoolCatalog()
        guard gen == analysisGeneration else { return }

        guard let profile = currentProfile else {
            genshinSummaries = [:]
            starRailSummaries = [:]
            zzzSummaries = [:]
            poolStripItems = []
            hubDigest = nil
            return
        }

        do {
            switch targetGame {
            case .genshin:
                let snapshot = try await archiveService.analyzeGenshin(profile: profile, catalog: catalog)
                guard gen == analysisGeneration else { return }
                genshinSummaries = snapshot.summariesByPool
                poolStripItems = snapshot.poolStripItems
                hubDigest = snapshot.hubDigest
            case .starRail:
                let snapshot = try await archiveService.analyzeStarRail(profile: profile, catalog: catalog)
                guard gen == analysisGeneration else { return }
                starRailSummaries = snapshot.summariesByPool
                poolStripItems = snapshot.poolStripItems
                hubDigest = snapshot.hubDigest
            case .zzz:
                let snapshot = try await archiveService.analyzeZZZ(profile: profile, catalog: catalog)
                guard gen == analysisGeneration else { return }
                zzzSummaries = snapshot.summariesByPool
                poolStripItems = snapshot.poolStripItems
                hubDigest = snapshot.hubDigest
            default:
                poolStripItems = []
                hubDigest = nil
            }
        } catch is CancellationError {
            return
        } catch {
            guard gen == analysisGeneration else { return }
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    public func startDirectSync() {
        if !syncService.canDirectSync {
            // 演示模式无网络直连时模拟完成刷新（走受管理的 syncTask 防止竞态）。
            startSyncTask(syncedGame: nil) {
                try await Task.sleep(for: .milliseconds(400))
            }
            return
        }
        guard let role = associatedRoleForCurrentUID else {
            errorPresentation = ErrorPresentationMapper.map(MiraError.noGameRole)
            return
        }
        let service = syncService
        startSyncTask(syncedGame: role.game) { [weak self] in
            let authKey = try await service.fetchAuthKey(for: role)
            try await service.sync(authKey: authKey, preferredRole: role) { [weak self] progress in
                await MainActor.run { self?.syncProgress = progress }
            }
        }
    }

    public func startSyncFromURL(_ rawURL: String) {
        guard let authKey = ClipboardURLDetector.parse(rawText: rawURL) else {
            errorPresentation = ErrorPresentationMapper.map(MiraError.invalidGachaURL)
            return
        }
        selectedGame = authKey.game
        let service = syncService
        startSyncTask(syncedGame: authKey.game) { [weak self] in
            try await service.sync(authKey: authKey, preferredRole: nil) { [weak self] progress in
                await MainActor.run { self?.syncProgress = progress }
            }
        }
    }

    public func cancelSync() {
        syncGeneration &+= 1
        activeSyncTask?.cancel()
        activeSyncTask = nil
        isSyncing = false
        syncProgress = nil
    }

    public func exportUIGFv4Data() async throws -> Data {
        try await archiveService.exportUIGFv4Data()
    }

    public func importArchiveData(_ data: Data) async {
        do {
            let added = try await archiveService.importArchiveData(data)
            importResultNotice = String(localized: .syncImportCompleted(added))
            await notifyAfterMutation(syncedGame: nil)
        } catch is CancellationError {
            return
        } catch {
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    private func startSyncTask(
        syncedGame: GameID?,
        _ operation: @escaping @MainActor () async throws -> Void
    ) {
        activeSyncTask?.cancel()
        syncGeneration &+= 1
        let gen = syncGeneration
        isSyncing = true
        errorPresentation = nil
        activeSyncTask = Task { [weak self] in
            defer {
                if let self, self.syncGeneration == gen {
                    self.isSyncing = false
                    self.syncProgress = nil
                }
            }
            do {
                try await operation()
                guard let self, self.syncGeneration == gen else { return }
                await self.notifyAfterMutation(syncedGame: syncedGame)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.syncGeneration == gen else { return }
                self.errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }

    private func notifyAfterMutation(syncedGame: GameID?) async {
        if let onProfilesChanged {
            await onProfilesChanged(syncedGame)
        } else {
            await reload()
        }
    }
}
