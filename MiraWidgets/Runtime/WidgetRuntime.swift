import FeatureCheckin
import FeatureNotes
import Foundation
import MiraDomain
import MiraNetwork
import MiraStorage
import MiraUI
import Synchronization

/// 小组件非交互占位验证器，遇极验直接上报后台需验证错误。
private nonisolated struct WidgetNoOpCaptchaSolver: CaptchaSolving {
    func solve(_ challenge: CaptchaChallenge) async throws -> CaptchaSolution {
        throw MiraError.captchaRequiredInBackground
    }
}

nonisolated struct WidgetSingleNoteResult: Sendable {
    let snapshot: GameNoteSnapshot?
    let isStale: Bool
}

nonisolated struct WidgetMultiNoteResult: Sendable {
    let snapshots: [GameNoteSnapshot]
    let isStale: Bool
}

/// WidgetKit 扩展运行时：复用共享 Keychain 与 App Group SQLite。
nonisolated enum WidgetRuntime {
    private struct Services {
        let sessionStore: SharedKeychainStore
        let roleStore: GRDBRoleCacheStore
        let logStore: GRDBCheckinLogStore
        let snapshotCache: FileNoteSnapshotCache
        let preferencesStore: AppGroupPreferencesStore
        let notesAPI: NotesAPI
        let queueRunner: CheckinQueueRunner
    }

    private static let sharedSnapshotCache = FileNoteSnapshotCache.shared
    private static let sharedPreferences = AppGroupPreferencesStore.shared
    /// 进程内复用唯一 `DatabasePool` 与传输栈；首次打开失败不缓存 `nil` 以便后续重试。
    private static let cachedServices = Mutex<Services?>(nil)
    /// 同进程内多个小组件同时刷新时的静默签到单飞锁，防止双倍并发请求与重复通知。
    private static let silentCheckinRunning = Mutex<Bool>(false)

    private static func resolveServices() async -> Services? {
        let services: Services? = cachedServices.withLock { existing in
            if let existing {
                return existing
            }
            guard let created = makeServices() else {
                return nil
            }
            existing = created
            return created
        }
        if let services {
            // 主 App 可能在小组件扩展保活期间修改账号凭证，每次刷新先失效内存缓存再重读共享 Keychain。
            await services.sessionStore.invalidateCache()
        }
        return services
    }

    private static func makeServices() -> Services? {
        guard let database = try? MiraDatabase.openShared() else {
            return nil
        }
        let configProvider = BundledProtocolConfig()
        let accessGroup = SecKeychainBackend.resolveAccessGroup()
        let keychainStore = SharedKeychainStore(
            backend: SecKeychainBackend(accessGroup: accessGroup),
            syncPolicy: .localOnly
        )
        let httpClient = URLSessionHTTPClient()
        let captchaSolver = WidgetNoOpCaptchaSolver()
        let executor = CoreTransportExecutor(
            transport: httpClient,
            sessionStore: keychainStore,
            configProvider: configProvider,
            captchaSolver: captchaSolver
        )
        let refreshCoordinator = SessionRefreshCoordinator(
            sessionStore: keychainStore,
            executor: executor
        )
        let pipeline = RequestPipeline(
            executor: executor,
            refreshCoordinator: refreshCoordinator,
            sessionStore: keychainStore
        )
        let roleStore = GRDBRoleCacheStore(database: database)
        let logStore = GRDBCheckinLogStore(database: database)
        let snapshotCache = sharedSnapshotCache
        let preferencesStore = sharedPreferences
        let notesAPI = NotesAPI(pipeline: pipeline, snapshotCache: snapshotCache, timeoutSeconds: 8)
        let checkinAPI = CheckinAPI(
            pipeline: pipeline,
            configProvider: configProvider,
            captchaSolver: captchaSolver
        )
        let queueRunner = CheckinQueueRunner(
            sessionStore: keychainStore,
            roleStore: roleStore,
            checkinService: checkinAPI,
            logStore: logStore,
            preferencesStore: preferencesStore,
            interRequestDelayMs: 300
        )
        return Services(
            sessionStore: keychainStore,
            roleStore: roleStore,
            logStore: logStore,
            snapshotCache: snapshotCache,
            preferencesStore: preferencesStore,
            notesAPI: notesAPI,
            queueRunner: queueRunner
        )
    }

    static func loadNoteEligibleRoles() async -> [GameRole] {
        guard let services = await resolveServices() else { return [] }
        let sessions = (try? await services.sessionStore.allSessions()) ?? []
        let roles = (try? await services.roleStore.allRoles()) ?? []
        return services.preferencesStore.noteDisplayPolicy().apply(
            to: roles,
            sessions: sessions,
            includeHidden: true
        )
    }

    static func fetchSingleSnapshot(
        roleID: String?,
        triggerSilentCheckin: Bool
    ) async -> WidgetSingleNoteResult {
        guard let services = await resolveServices() else {
            let cached = fallbackCachedSnapshot(roleID: roleID)
            return WidgetSingleNoteResult(snapshot: cached, isStale: cached != nil)
        }

        let sessions = (try? await services.sessionStore.allSessions()) ?? []
        let allRoles = (try? await services.roleStore.allRoles()) ?? []
        let orderedRoles = services.preferencesStore.noteDisplayPolicy().apply(
            to: allRoles,
            sessions: sessions,
            includeHidden: true
        )

        let targetRole: GameRole? =
            if let roleID,
                let matched = orderedRoles.first(where: {
                    GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid) == roleID
                })
            {
                matched
            } else {
                orderedRoles.first
            }

        guard let role = targetRole,
            let session = sessions.first(where: { $0.id == role.accountID })
        else {
            let cached = fallbackCachedSnapshot(roleID: roleID)
            return WidgetSingleNoteResult(snapshot: cached, isStale: cached != nil)
        }

        var result: WidgetSingleNoteResult
        do {
            let fresh = try await services.notesAPI.fetchNote(for: role, session: session)
            await StaminaNotificationScheduler.syncSingle(fresh, preferencesStore: services.preferencesStore)
            result = WidgetSingleNoteResult(snapshot: fresh, isStale: false)
        } catch {
            MiraLog.notes.notice(
                "Widget single fetch fell back to cache: \(error.localizedDescription, privacy: .public)"
            )
            let cached = services.snapshotCache.snapshot(game: role.game, uid: role.uid)
            result = WidgetSingleNoteResult(snapshot: cached, isStale: cached != nil)
        }

        if triggerSilentCheckin {
            await performSilentCheckinIfNeeded(services: services)
        }
        return result
    }

    static func fetchMultiSnapshots(
        limit: Int,
        triggerSilentCheckin: Bool
    ) async -> WidgetMultiNoteResult {
        guard let services = await resolveServices() else {
            let cached = Array(sharedSnapshotCache.loadAll().values.prefix(limit))
            return WidgetMultiNoteResult(snapshots: cached, isStale: !cached.isEmpty)
        }

        let sessions = (try? await services.sessionStore.allSessions()) ?? []
        let allRoles = (try? await services.roleStore.allRoles()) ?? []
        let visibleRoles = services.preferencesStore.noteDisplayPolicy().apply(
            to: allRoles,
            sessions: sessions,
            includeHidden: false
        )
        let orderedRoles = Array(visibleRoles.prefix(limit))
        let sessionByID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })

        var snapshots: [GameNoteSnapshot] = []
        var anyStale = false

        for role in orderedRoles {
            guard let session = sessionByID[role.accountID] else { continue }
            do {
                let fresh = try await services.notesAPI.fetchNote(for: role, session: session)
                snapshots.append(fresh)
            } catch {
                anyStale = true
                if let cached = services.snapshotCache.snapshot(game: role.game, uid: role.uid) {
                    snapshots.append(cached)
                }
            }
        }

        // 传入完整磁盘缓存快照（已包含刚刷新项），避免中号小组件仅展示前 3 项时误删第 4+ 个角色的体力满额通知。
        let allCachedSnapshots = Array(services.snapshotCache.loadAll().values)
        if !allCachedSnapshots.isEmpty {
            let visibleKeys = Set(visibleRoles.map { GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid) })
            await StaminaNotificationScheduler.syncAll(
                snapshots: allCachedSnapshots,
                visibleRoleKeys: visibleKeys,
                preferencesStore: services.preferencesStore
            )
        }

        if triggerSilentCheckin {
            await performSilentCheckinIfNeeded(services: services)
        }
        return WidgetMultiNoteResult(snapshots: snapshots, isStale: anyStale)
    }

    /// 节流触发后台静默签到（30 分钟冷却 + 进程内单飞锁防多组件并发重复执行）。
    private static func performSilentCheckinIfNeeded(services: Services) async {
        let acquired = silentCheckinRunning.withLock { running -> Bool in
            guard !running else { return false }
            guard services.preferencesStore.widgetSilentCheckinState().shouldAttemptNow() else {
                return false
            }
            running = true
            // 立即写入尝试时间占位，挡住同毫秒内到达的其余小组件刷新请求。
            services.preferencesStore.recordWidgetSilentCheckinAttempt(allCompletedToday: false)
            return true
        }
        guard acquired else { return }
        defer { silentCheckinRunning.withLock { $0 = false } }

        do {
            let items = try await services.queueRunner.buildTargets()
            guard !items.isEmpty else { return }
            let summary = try await services.queueRunner.runBatch(
                targets: items.map(\.target),
                interactive: false,
                timeoutSeconds: 8,
                skipLocallySignedToday: true
            )
            let allDone = summary.failedCount == 0 && summary.needsCaptchaCount == 0
            services.preferencesStore.recordWidgetSilentCheckinAttempt(allCompletedToday: allDone)

            let hasNewActivity = summary.succeededCount > 0 || summary.needsCaptchaCount > 0 || summary.failedCount > 0
            if hasNewActivity {
                let message = CheckinNotificationService.formatSummaryMessage(summary)
                let mode = services.preferencesStore.checkinNotificationMode()
                await CheckinNotificationService.postCheckinResult(
                    summary: summary,
                    message: message,
                    mode: mode
                )
            }
            MiraLog.checkin.info(
                "Widget silent checkin ok=\(summary.succeededCount, privacy: .public) already=\(summary.alreadySignedCount, privacy: .public) captcha=\(summary.needsCaptchaCount, privacy: .public) failed=\(summary.failedCount, privacy: .public)"
            )
        } catch {
            MiraLog.checkin.notice("Widget silent checkin skipped: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func fallbackCachedSnapshot(roleID: String?) -> GameNoteSnapshot? {
        let all = sharedSnapshotCache.loadAll()
        if let roleID, let direct = all[roleID] {
            return direct
        }
        return all.values.first
    }

    static func placeholderSnapshots(now: Date = Date()) -> [GameNoteSnapshot] {
        let demoAccount = UUID(uuidString: "D2000000-0000-4000-8000-000000000001") ?? UUID()
        return [
            .genshin(
                GenshinNoteSnapshot(
                    accountID: demoAccount,
                    region: .cn,
                    roleUID: "100000101",
                    roleNickname: String(localized: .widgetPlaceholderGenshin),
                    fetchedAt: now,
                    currentResin: 168,
                    maxResin: 200,
                    resinRecoverySeconds: 32 * GenshinNoteSnapshot.secondsPerResin,
                    finishedTaskNum: 4,
                    totalTaskNum: 4,
                    isExtraTaskRewardReceived: true,
                    currentHomeCoin: 1_840,
                    maxHomeCoin: 2_400,
                    currentExpeditionNum: 5,
                    maxExpeditionNum: 5
                )
            ),
            .starRail(
                StarRailNoteSnapshot(
                    accountID: demoAccount,
                    region: .cn,
                    roleUID: "100000202",
                    roleNickname: String(localized: .widgetPlaceholderStarrail),
                    fetchedAt: now,
                    currentStamina: 248,
                    maxStamina: 300,
                    staminaRecoverySeconds: 52 * StarRailNoteSnapshot.secondsPerStamina,
                    currentReserveStamina: 1_240,
                    currentTrainScore: 500,
                    maxTrainScore: 500,
                    currentRogueScore: 14_000,
                    maxRogueScore: 18_000,
                    acceptedExpeditionNum: 4,
                    totalExpeditionNum: 4
                )
            ),
            .zzz(
                ZZZNoteSnapshot(
                    accountID: demoAccount,
                    region: .cn,
                    roleUID: "100000303",
                    roleNickname: String(localized: .widgetPlaceholderZzz),
                    fetchedAt: now,
                    currentEnergy: 196,
                    maxEnergy: 240,
                    energyRecoverySeconds: 44 * ZZZNoteSnapshot.secondsPerEnergy,
                    currentVitality: 400,
                    maxVitality: 400,
                    vhsSaleState: "SaleStateDone",
                    cardSignState: "CardSignNo",
                    bountyNum: 3,
                    bountyTotal: 4,
                    weeklyTaskCurrent: 900,
                    weeklyTaskMax: 1_200
                )
            ),
        ]
    }
}
