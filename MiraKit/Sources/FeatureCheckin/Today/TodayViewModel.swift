import Foundation
import MiraDomain
import MiraUI
import Observation

@MainActor
@Observable
public final class TodayViewModel {
    public var items: [CheckinQueueItem] = []
    public var sessions: [AccountSession] = []
    public var expiredAccountIDs: Set<UUID> = []
    public var cnMissionSummaries: [UUID: CNMissionSummary] = [:]
    public var runningMissionAccountIDs: Set<UUID> = []
    public var isRunningBatch = false
    public var isLoading = false
    public var lastError: ErrorPresentation?
    /// 前台自动刷新节流时间点（60s 内切回前台不重复发请求）。
    private var lastLoadedAt: Date?
    private var reloadGeneration: UInt64 = 0

    private let preferencesStore: (any AppPreferencesStoring)?
    public let queueRunner: CheckinQueueRunner

    public init(
        queueRunner: CheckinQueueRunner,
        preferencesStore: (any AppPreferencesStoring)? = nil
    ) {
        self.queueRunner = queueRunner
        self.preferencesStore = preferencesStore
    }

    public convenience init(
        sessionStore: any SessionStoring,
        roleStore: any RoleCacheStoring,
        checkinService: any CheckinServing,
        cnMissionsService: any CNMissionsServing,
        logStore: any CheckinLogStoring,
        preferencesStore: (any AppPreferencesStoring)? = nil
    ) {
        let runner = CheckinQueueRunner(
            sessionStore: sessionStore,
            roleStore: roleStore,
            checkinService: checkinService,
            cnMissionsService: cnMissionsService,
            logStore: logStore,
            preferencesStore: preferencesStore
        )
        self.init(queueRunner: runner, preferencesStore: preferencesStore)
    }

    public var collapsibleSignedItems: [CheckinQueueItem] {
        items.filter(isCompletedToday)
    }

    public var collapsibleResignableCount: Int {
        collapsibleSignedItems.filter { $0.status?.canResign == true }.count
    }

    public var activePendingItems: [CheckinQueueItem] {
        items.filter { !isCompletedToday($0) }
    }

    public var completedCount: Int {
        items.filter(isCompletedToday).count
    }

    public func isCompletedToday(_ item: CheckinQueueItem) -> Bool {
        if case .succeeded = item.runState {
            return true
        }
        return item.status?.isSignedToday == true
    }

    public func applyWorkspaceSnapshot(
        sessions: [AccountSession],
        roles: [GameRole],
        force: Bool = false
    ) async {
        if !force, let lastLoadedAt, Date().timeIntervalSince(lastLoadedAt) < 60 {
            return
        }
        let built = CheckinQueueRunner.buildTargets(sessions: sessions, roles: roles)
        await refreshStatuses(sessions: sessions, builtItems: built)
    }

    public func reload(force: Bool = false) async {
        if !force, let lastLoadedAt, Date().timeIntervalSince(lastLoadedAt) < 60 {
            return
        }
        reloadGeneration &+= 1
        let gen = reloadGeneration
        isLoading = true
        defer {
            if gen == reloadGeneration {
                isLoading = false
            }
        }
        do {
            let loaded = try await queueRunner.loadSessionsAndTargets()
            guard gen == reloadGeneration else { return }
            await performStatusFetch(sessions: loaded.sessions, builtItems: loaded.items, generation: gen)
        } catch is CancellationError {
            return
        } catch {
            guard gen == reloadGeneration else { return }
            lastError = ErrorPresentationMapper.map(error)
        }
    }

    private func refreshStatuses(sessions: [AccountSession], builtItems: [CheckinQueueItem]) async {
        reloadGeneration &+= 1
        let gen = reloadGeneration
        isLoading = true
        defer {
            if gen == reloadGeneration {
                isLoading = false
            }
        }
        await performStatusFetch(sessions: sessions, builtItems: builtItems, generation: gen)
    }

    private func performStatusFetch(
        sessions loadedSessions: [AccountSession],
        builtItems: [CheckinQueueItem],
        generation gen: UInt64
    ) async {
        do {
            async let statusesTask = queueRunner.fetchStatuses(for: builtItems, timeoutSeconds: 15)
            async let missionsTask = queueRunner.fetchCNMissionSummaries(for: loadedSessions)
            let fetched = try await statusesTask
            let summaries = await missionsTask
            guard gen == reloadGeneration else { return }

            sessions = loadedSessions
            items = fetched.items
            expiredAccountIDs = fetched.expiredAccountIDs
            cnMissionSummaries = summaries
            lastLoadedAt = Date()
            lastError = nil
            syncWidgetCompletionFlagIfAllSigned()
        } catch is CancellationError {
            return
        } catch {
            guard gen == reloadGeneration else { return }
            lastError = ErrorPresentationMapper.map(error)
        }
    }

    public func runAllCheckins() async {
        guard !isRunningBatch else {
            return
        }
        // 仅执行未签条目，避免重复请求并产生冗余日志。
        let pendingTargets = activePendingItems.map(\.target)
        guard !pendingTargets.isEmpty else {
            return
        }

        isRunningBatch = true
        defer {
            isRunningBatch = false
            // 批次取消或异常退出时将未完成条目恢复为 .idle，防止卡在转圈态。
            for index in items.indices {
                if case .queued = items[index].runState {
                    items[index].runState = .idle
                } else if case .running = items[index].runState {
                    items[index].runState = .idle
                }
            }
        }

        let targetSet = Set(pendingTargets)
        for index in items.indices where targetSet.contains(items[index].target) {
            items[index].runState = .queued
        }

        do {
            _ = try await queueRunner.runBatch(
                targets: pendingTargets,
                interactive: true,
                timeoutSeconds: 15
            ) { [weak self] target, state in
                await self?.applyStateUpdate(target: target, state: state)
            }
            syncWidgetCompletionFlagIfAllSigned()
        } catch is CancellationError {
            return
        } catch {
            lastError = ErrorPresentationMapper.map(error)
        }
    }

    public func runSingleCheckin(_ item: CheckinQueueItem) async {
        applyStateUpdate(target: item.target, state: .running)
        do {
            let resultState = try await queueRunner.runSingle(
                target: item.target,
                interactive: true,
                timeoutSeconds: 15
            )
            applyStateUpdate(target: item.target, state: resultState)
            syncWidgetCompletionFlagIfAllSigned()
        } catch is CancellationError {
            applyStateUpdate(target: item.target, state: .idle)
        } catch {
            let presentation = ErrorPresentationMapper.map(error)
            applyStateUpdate(target: item.target, state: .failed(errorCode: presentation.diagnosticCode))
            lastError = presentation
        }
    }

    public func performResign(_ item: CheckinQueueItem) async {
        let previousState = items.first(where: { $0.target == item.target })?.runState ?? item.runState
        applyStateUpdate(target: item.target, state: .running)
        do {
            let refreshed = try await queueRunner.performResign(target: item.target, timeoutSeconds: 15)
            if let index = items.firstIndex(where: { $0.target == item.target }) {
                items[index].status = refreshed
                items[index].runState =
                    refreshed.isSignedToday ? .succeeded(totalSignDays: refreshed.totalSignDays) : .idle
            }
        } catch is CancellationError {
            applyStateUpdate(target: item.target, state: previousState)
        } catch {
            applyStateUpdate(target: item.target, state: previousState)
            lastError = ErrorPresentationMapper.map(error)
        }
    }

    public func runCNMissions(for accountID: UUID) async {
        guard runningMissionAccountIDs.insert(accountID).inserted else {
            return
        }
        defer { runningMissionAccountIDs.remove(accountID) }

        do {
            cnMissionSummaries[accountID] = try await queueRunner.runCNMissions(for: accountID)
        } catch is CancellationError {
            return
        } catch {
            lastError = ErrorPresentationMapper.map(error)
        }
    }

    public func recentLogs() async -> [CheckinLog] {
        await queueRunner.recentLogs(limit: 2_000)
    }

    private func syncWidgetCompletionFlagIfAllSigned() {
        if !items.isEmpty && activePendingItems.isEmpty {
            preferencesStore?.markCheckinCompletedToday()
        }
    }

    private func applyStateUpdate(target: CheckinTarget, state: CheckinTaskRunState) {
        guard let index = items.firstIndex(where: { $0.target == target }) else {
            return
        }
        items[index].runState = state
        if case .succeeded(let totalDays, _) = state, let current = items[index].status {
            items[index].status = CheckinStatus(
                isSignedToday: true,
                totalSignDays: totalDays ?? current.totalSignDays,
                missedDays: current.missedDays,
                serverDate: current.serverDate,
                resign: current.resign
            )
        }
    }
}
