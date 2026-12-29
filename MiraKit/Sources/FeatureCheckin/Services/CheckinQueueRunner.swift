import Foundation
import MiraDomain

public nonisolated enum CheckinTaskRunState: Sendable, Equatable {
    case idle
    case queued
    case running
    case needsCaptcha
    case succeeded(totalSignDays: Int?, alreadySigned: Bool = false)
    case failed(errorCode: String)
}

public nonisolated struct CheckinQueueItem: Sendable, Identifiable, Equatable {
    public var id: String {
        switch target {
        case .cnRole(let accountID, let role):
            "cn:\(accountID.uuidString):\(role.id)"
        case .osGame(let accountID, let game):
            "os:\(accountID.uuidString):\(game.rawValue)"
        }
    }

    public let target: CheckinTarget
    public let accountDisplayName: String
    public var status: CheckinStatus?
    public var runState: CheckinTaskRunState

    public init(
        target: CheckinTarget,
        accountDisplayName: String,
        status: CheckinStatus? = nil,
        runState: CheckinTaskRunState = .idle
    ) {
        self.target = target
        self.accountDisplayName = accountDisplayName
        self.status = status
        self.runState = runState
    }
}

public nonisolated struct CheckinBatchSummary: Sendable, Equatable {
    public let succeededCount: Int
    public let alreadySignedCount: Int
    public let needsCaptchaCount: Int
    public let failedCount: Int

    public init(
        succeededCount: Int,
        alreadySignedCount: Int,
        needsCaptchaCount: Int,
        failedCount: Int
    ) {
        self.succeededCount = succeededCount
        self.alreadySignedCount = alreadySignedCount
        self.needsCaptchaCount = needsCaptchaCount
        self.failedCount = failedCount
    }
}

/// 每日签到队列引擎：跨账号并发、同账号 400ms 串行节流；后台非交互模式遇风控直接写 `needs_captcha`。
public actor CheckinQueueRunner {
    private let sessionStore: any SessionStoring
    private let roleStore: any RoleCacheStoring
    private let checkinService: any CheckinServing
    private let cnMissionsService: (any CNMissionsServing)?
    private let logStore: any CheckinLogStoring
    private let preferencesStore: (any AppPreferencesStoring)?
    private let interRequestDelayMs: Int

    public init(
        sessionStore: any SessionStoring,
        roleStore: any RoleCacheStoring,
        checkinService: any CheckinServing,
        cnMissionsService: (any CNMissionsServing)? = nil,
        logStore: any CheckinLogStoring,
        preferencesStore: (any AppPreferencesStoring)? = nil,
        interRequestDelayMs: Int = 400
    ) {
        self.sessionStore = sessionStore
        self.roleStore = roleStore
        self.checkinService = checkinService
        self.cnMissionsService = cnMissionsService
        self.logStore = logStore
        self.preferencesStore = preferencesStore
        self.interRequestDelayMs = interRequestDelayMs
    }

    public func fetchStatuses(
        for items: [CheckinQueueItem],
        timeoutSeconds: TimeInterval = 15
    ) async throws -> (items: [CheckinQueueItem], expiredAccountIDs: Set<UUID>) {
        guard !items.isEmpty else { return ([], []) }

        struct AccountStatusResult: Sendable {
            let updates: [(index: Int, status: CheckinStatus)]
            let expiredAccountID: UUID?
        }

        let indexedByAccount = Dictionary(grouping: items.enumerated().map { ($0.offset, $0.element) }) {
            $0.1.target.accountID
        }
        var updated = items
        var expiredIDs: Set<UUID> = []

        try await withThrowingTaskGroup(of: AccountStatusResult.self) { group in
            for (accountID, entries) in indexedByAccount {
                group.addTask {
                    var updates: [(Int, CheckinStatus)] = []
                    var expired: UUID?
                    for (idx, item) in entries {
                        try Task.checkCancellation()
                        do {
                            let status = try await self.checkinService.fetchStatus(
                                target: item.target,
                                timeoutSeconds: timeoutSeconds
                            )
                            updates.append((idx, status))
                        } catch MiraError.sessionExpired(let expiredAccountID) {
                            expired = expiredAccountID ?? accountID
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            // 单项状态失败不阻断其余游戏展示。
                        }
                    }
                    return AccountStatusResult(updates: updates, expiredAccountID: expired)
                }
            }
            for try await partial in group {
                for (idx, status) in partial.updates {
                    updated[idx].status = status
                    if status.isSignedToday {
                        updated[idx].runState = .succeeded(totalSignDays: status.totalSignDays)
                    }
                }
                if let expired = partial.expiredAccountID {
                    expiredIDs.insert(expired)
                }
            }
        }
        return (updated, expiredIDs)
    }

    /// 按协议粒度构造任务：CN 按角色展开，OS 按账号内去重游戏展开。
    public func buildTargets(accountIDs: Set<UUID>? = nil) async throws -> [CheckinQueueItem] {
        let allSessions = try await sessionStore.allSessions()
        let allRoles = try await roleStore.allRoles()
        let filteredSessions =
            if let accountIDs {
                allSessions.filter { accountIDs.contains($0.id) }
            } else {
                allSessions
            }
        return Self.buildTargets(sessions: filteredSessions, roles: allRoles)
    }

    public nonisolated static func buildTargets(
        sessions: [AccountSession],
        roles: [GameRole]
    ) -> [CheckinQueueItem] {
        let rolesByAccount = Dictionary(grouping: roles, by: \.accountID)
        var items: [CheckinQueueItem] = []
        for session in sessions {
            let accountRoles = rolesByAccount[session.id] ?? []
            switch session.region {
            case .cn:
                for role in accountRoles where GameManifest.supportsCheckin(game: role.game, in: .cn) {
                    items.append(
                        CheckinQueueItem(
                            target: .cnRole(accountID: session.id, role: role),
                            accountDisplayName: session.effectiveDisplayName
                        )
                    )
                }
            case .os:
                var seenGames: Set<GameID> = []
                for role in accountRoles where GameManifest.supportsCheckin(game: role.game, in: .os) {
                    if seenGames.insert(role.game).inserted {
                        items.append(
                            CheckinQueueItem(
                                target: .osGame(accountID: session.id, game: role.game),
                                accountDisplayName: session.effectiveDisplayName
                            )
                        )
                    }
                }
            }
        }
        return items
    }

    public func loadSessionsAndTargets() async throws -> (sessions: [AccountSession], items: [CheckinQueueItem]) {
        let sessions = try await sessionStore.allSessions()
        let roles = try await roleStore.allRoles()
        return (sessions, Self.buildTargets(sessions: sessions, roles: roles))
    }

    public func performResign(target: CheckinTarget, timeoutSeconds: TimeInterval = 15) async throws -> CheckinStatus {
        _ = try await checkinService.performResign(target: target)
        await recordLog(
            accountID: target.accountID,
            game: target.game,
            roleUID: target.roleUID,
            roleNickname: target.roleNickname,
            actionType: .resign,
            status: .succeeded
        )
        return try await checkinService.fetchStatus(target: target, timeoutSeconds: timeoutSeconds)
    }

    public func fetchCNMissionSummaries(for sessions: [AccountSession]) async -> [UUID: CNMissionSummary] {
        guard let cnMissionsService else { return [:] }
        let eligible = sessions.filter { $0.region == .cn && $0.credentialTier == .fullSToken }
        guard !eligible.isEmpty else { return [:] }

        var result: [UUID: CNMissionSummary] = [:]
        await withTaskGroup(of: (UUID, CNMissionSummary?).self) { group in
            for session in eligible {
                group.addTask {
                    let summary = try? await cnMissionsService.fetchSummary(accountID: session.id)
                    return (session.id, summary)
                }
            }
            for await (id, summary) in group {
                if let summary {
                    result[id] = summary
                }
            }
        }
        return result
    }

    public func runCNMissions(for accountID: UUID) async throws -> CNMissionSummary {
        guard let cnMissionsService else {
            throw MiraError.sessionExpired(accountID: accountID)
        }
        let summary = try await cnMissionsService.runDailyMissions(
            accountID: accountID,
            forumID: 26,
            gids: "2",
            cancelUpvoteAfter: false
        )
        await recordLog(
            accountID: accountID,
            game: .genshin,
            roleUID: nil,
            roleNickname: nil,
            actionType: .bbsMission,
            status: .succeeded
        )
        return summary
    }

    public func recentLogs(limit: Int = 2_000) async -> [CheckinLog] {
        do {
            return try await logStore.recentLogs(limit: limit)
        } catch {
            MiraLog.checkin.notice("Failed to read checkin logs: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// 批量执行签到队列；`skipLocallySignedToday` 开启时依本地当日日志直接跳过已签项。
    public func runBatch(
        targets: [CheckinTarget],
        interactive: Bool,
        timeoutSeconds: TimeInterval? = nil,
        skipLocallySignedToday: Bool = false,
        onItemUpdate: (@Sendable (CheckinTarget, CheckinTaskRunState) async -> Void)? = nil
    ) async throws -> CheckinBatchSummary {
        var remainingTargets = targets
        var preSkippedCount = 0

        if skipLocallySignedToday, !targets.isEmpty {
            let signedKeys = await locallySignedKeysToday()
            var pending: [CheckinTarget] = []
            for target in targets {
                if signedKeys.contains(Self.localLogKey(for: target)) {
                    preSkippedCount += 1
                    await onItemUpdate?(target, .succeeded(totalSignDays: nil, alreadySigned: true))
                } else {
                    pending.append(target)
                }
            }
            remainingTargets = pending
        }

        let grouped = Dictionary(grouping: remainingTargets, by: \.accountID)

        var succeeded = 0
        var alreadySigned = preSkippedCount
        var needsCaptcha = 0
        var failed = 0

        try await withThrowingTaskGroup(of: CheckinBatchSummary.self) { group in
            for (_, accountTargets) in grouped {
                group.addTask {
                    try await self.runSerialForSingleAccount(
                        targets: accountTargets,
                        interactive: interactive,
                        timeoutSeconds: timeoutSeconds,
                        onItemUpdate: onItemUpdate
                    )
                }
            }
            for try await partial in group {
                succeeded += partial.succeededCount
                alreadySigned += partial.alreadySignedCount
                needsCaptcha += partial.needsCaptchaCount
                failed += partial.failedCount
            }
        }

        let summary = CheckinBatchSummary(
            succeededCount: succeeded,
            alreadySignedCount: alreadySigned,
            needsCaptchaCount: needsCaptcha,
            failedCount: failed
        )
        if !targets.isEmpty && summary.failedCount == 0 && summary.needsCaptchaCount == 0 {
            preferencesStore?.markCheckinCompletedToday()
        }
        return summary
    }

    private func locallySignedKeysToday(now: Date = Date()) async -> Set<String> {
        guard let logs = try? await logStore.recentLogs(limit: 200) else {
            return []
        }
        let today = MiHoYoClock.shanghaiDateString(for: now)
        var keys: Set<String> = []
        for log in logs {
            guard log.actionType == .sign,
                log.status == .succeeded || log.status == .alreadySigned,
                MiHoYoClock.shanghaiDateString(for: log.executedAt) == today
            else {
                continue
            }
            if let uid = log.roleUID, !uid.isEmpty {
                keys.insert("\(log.accountID.uuidString):\(log.game.rawValue):\(uid)")
            } else {
                keys.insert("\(log.accountID.uuidString):\(log.game.rawValue)")
            }
        }
        return keys
    }

    private static func localLogKey(for target: CheckinTarget) -> String {
        switch target {
        case .cnRole(let accountID, let role):
            "\(accountID.uuidString):\(role.game.rawValue):\(role.uid)"
        case .osGame(let accountID, let game):
            "\(accountID.uuidString):\(game.rawValue)"
        }
    }

    public func runSingle(
        target: CheckinTarget,
        interactive: Bool,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> CheckinTaskRunState {
        try Task.checkCancellation()
        do {
            let status = try await checkinService.fetchStatus(target: target, timeoutSeconds: timeoutSeconds)
            if status.isSignedToday {
                await recordSignLog(target: target, status: .alreadySigned)
                return .succeeded(totalSignDays: status.totalSignDays, alreadySigned: true)
            }

            let result = try await checkinService.performCheckin(
                target: target,
                interactive: interactive,
                timeoutSeconds: timeoutSeconds
            )
            let finalDays = result.totalSignDays ?? (status.totalSignDays + (result.alreadySigned ? 0 : 1))
            await recordSignLog(target: target, status: result.alreadySigned ? .alreadySigned : .succeeded)
            return .succeeded(totalSignDays: finalDays, alreadySigned: result.alreadySigned)
        } catch is CancellationError {
            // 取消绝不写失败日志。
            throw CancellationError()
        } catch MiraError.captchaCancelled, MiraError.captchaRequiredInBackground {
            await recordSignLog(
                target: target,
                status: .needsCaptcha,
                errorCode: MiraError.captchaRequiredInBackground.diagnosticCode
            )
            return .needsCaptcha
        } catch let error as MiraError {
            var serverCode: Int?
            var serverMsg: String?
            if case .serverError(let retcode, let message, _) = error {
                serverCode = retcode
                serverMsg = message
            }
            await recordSignLog(
                target: target,
                status: .failed,
                errorCode: error.diagnosticCode,
                serverRetcode: serverCode,
                rawServerMessage: serverMsg
            )
            MiraLog.checkin.error(
                "Checkin failed game=\(target.game.rawValue, privacy: .public) code=\(error.diagnosticCode, privacy: .public)"
            )
            return .failed(errorCode: error.diagnosticCode)
        } catch {
            await recordSignLog(target: target, status: .failed, errorCode: "UNKNOWN")
            return .failed(errorCode: "UNKNOWN")
        }
    }

    private func recordSignLog(
        target: CheckinTarget,
        status: CheckinLogStatus,
        errorCode: String? = nil,
        serverRetcode: Int? = nil,
        rawServerMessage: String? = nil
    ) async {
        await recordLog(
            accountID: target.accountID,
            game: target.game,
            roleUID: target.roleUID,
            roleNickname: target.roleNickname,
            actionType: .sign,
            status: status,
            errorCode: errorCode,
            serverRetcode: serverRetcode,
            rawServerMessage: rawServerMessage
        )
    }

    private func recordLog(
        accountID: UUID,
        game: GameID,
        roleUID: String?,
        roleNickname: String?,
        actionType: CheckinActionType,
        status: CheckinLogStatus,
        errorCode: String? = nil,
        serverRetcode: Int? = nil,
        rawServerMessage: String? = nil
    ) async {
        do {
            try await logStore.insert(
                CheckinLog(
                    accountID: accountID,
                    game: game,
                    roleUID: roleUID,
                    roleNickname: roleNickname,
                    actionType: actionType,
                    status: status,
                    errorCode: errorCode,
                    serverRetcode: serverRetcode,
                    rawServerMessage: rawServerMessage
                )
            )
        } catch {
            MiraLog.checkin.error(
                "Failed to persist checkin log game=\(game.rawValue, privacy: .public) err=\(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func runSerialForSingleAccount(
        targets: [CheckinTarget],
        interactive: Bool,
        timeoutSeconds: TimeInterval?,
        onItemUpdate: (@Sendable (CheckinTarget, CheckinTaskRunState) async -> Void)?
    ) async throws -> CheckinBatchSummary {
        var succeeded = 0
        var alreadySigned = 0
        var needsCaptcha = 0
        var failed = 0

        for (index, target) in targets.enumerated() {
            try Task.checkCancellation()
            await onItemUpdate?(target, .running)
            let state = try await runSingle(
                target: target,
                interactive: interactive,
                timeoutSeconds: timeoutSeconds
            )
            await onItemUpdate?(target, state)

            switch state {
            case .succeeded(_, let wasAlreadySigned):
                if wasAlreadySigned {
                    alreadySigned += 1
                } else {
                    succeeded += 1
                }
            case .needsCaptcha:
                needsCaptcha += 1
            case .failed:
                failed += 1
            case .idle, .queued, .running:
                break
            }

            if index + 1 < targets.count && interRequestDelayMs > 0 {
                try await Task.sleep(for: .milliseconds(interRequestDelayMs))
            }
        }

        return CheckinBatchSummary(
            succeededCount: succeeded,
            alreadySignedCount: alreadySigned,
            needsCaptchaCount: needsCaptcha,
            failedCount: failed
        )
    }
}
