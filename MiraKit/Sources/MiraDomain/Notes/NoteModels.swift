import Foundation

/// 原神实时便笺快照（每 8 分钟恢复 1 点原粹树脂，上限通常 200）。
public struct GenshinNoteSnapshot: Sendable, Codable, Equatable, Hashable {
    public static let secondsPerResin = 480

    public let accountID: UUID
    public let region: AccountRegion
    public let roleUID: String
    public let roleNickname: String
    public let fetchedAt: Date
    public let currentResin: Int
    public let maxResin: Int
    public let resinRecoverySeconds: Int
    public let finishedTaskNum: Int
    public let totalTaskNum: Int
    public let isExtraTaskRewardReceived: Bool
    public let currentHomeCoin: Int
    public let maxHomeCoin: Int
    public let currentExpeditionNum: Int
    public let maxExpeditionNum: Int
    public let hasSigned: Bool?
    public let weekActiveCurrent: Int?
    public let weekActiveTotal: Int?
    public let isFromNativeWidget: Bool

    public init(
        accountID: UUID,
        region: AccountRegion,
        roleUID: String,
        roleNickname: String,
        fetchedAt: Date = Date(),
        currentResin: Int,
        maxResin: Int = 200,
        resinRecoverySeconds: Int,
        finishedTaskNum: Int = 0,
        totalTaskNum: Int = 4,
        isExtraTaskRewardReceived: Bool = false,
        currentHomeCoin: Int = 0,
        maxHomeCoin: Int = 2_400,
        currentExpeditionNum: Int = 0,
        maxExpeditionNum: Int = 5,
        hasSigned: Bool? = nil,
        weekActiveCurrent: Int? = nil,
        weekActiveTotal: Int? = nil,
        isFromNativeWidget: Bool = true
    ) {
        self.accountID = accountID
        self.region = region
        self.roleUID = roleUID
        self.roleNickname = roleNickname
        self.fetchedAt = fetchedAt
        self.currentResin = currentResin
        self.maxResin = max(1, maxResin)
        self.resinRecoverySeconds = max(0, resinRecoverySeconds)
        self.finishedTaskNum = finishedTaskNum
        self.totalTaskNum = totalTaskNum
        self.isExtraTaskRewardReceived = isExtraTaskRewardReceived
        self.currentHomeCoin = currentHomeCoin
        self.maxHomeCoin = max(1, maxHomeCoin)
        self.currentExpeditionNum = currentExpeditionNum
        self.maxExpeditionNum = maxExpeditionNum
        self.hasSigned = hasSigned
        self.weekActiveCurrent = weekActiveCurrent
        self.weekActiveTotal = weekActiveTotal
        self.isFromNativeWidget = isFromNativeWidget
    }

    public var fullRecoveryDate: Date {
        fetchedAt.addingTimeInterval(TimeInterval(resinRecoverySeconds))
    }

    /// 按快照时刻与 8 分钟/点固定速率离线外推任意时刻的树脂值，避免小组件高频轮询服务器。
    public func projectedResin(at now: Date = Date()) -> Int {
        guard currentResin < maxResin else { return currentResin }
        let remaining = remainingSeconds(at: now)
        if remaining <= 0 {
            return maxResin
        }
        let missing = Int(ceil(Double(remaining) / Double(Self.secondsPerResin)))
        return min(maxResin, max(currentResin, maxResin - missing))
    }

    public func remainingSeconds(at now: Date = Date()) -> Int {
        max(0, Int(fullRecoveryDate.timeIntervalSince(now).rounded(.up)))
    }
}

/// 崩坏：星穹铁道实时便笺快照（每 6 分钟恢复 1 点开拓力，上限通常 300，支持后备开拓力）。
public struct StarRailNoteSnapshot: Sendable, Codable, Equatable, Hashable {
    public static let secondsPerStamina = 360

    public let accountID: UUID
    public let region: AccountRegion
    public let roleUID: String
    public let roleNickname: String
    public let fetchedAt: Date
    public let currentStamina: Int
    public let maxStamina: Int
    public let staminaRecoverySeconds: Int
    public let currentReserveStamina: Int
    public let isReserveStaminaFull: Bool
    public let currentTrainScore: Int
    public let maxTrainScore: Int
    public let currentRogueScore: Int
    public let maxRogueScore: Int
    public let rogueTournWeeklyCurrent: Int?
    public let rogueTournWeeklyMax: Int?
    public let acceptedExpeditionNum: Int
    public let totalExpeditionNum: Int
    public let hasSigned: Bool?
    public let isFromNativeWidget: Bool

    public init(
        accountID: UUID,
        region: AccountRegion,
        roleUID: String,
        roleNickname: String,
        fetchedAt: Date = Date(),
        currentStamina: Int,
        maxStamina: Int = 300,
        staminaRecoverySeconds: Int,
        currentReserveStamina: Int = 0,
        isReserveStaminaFull: Bool = false,
        currentTrainScore: Int = 0,
        maxTrainScore: Int = 500,
        currentRogueScore: Int = 0,
        maxRogueScore: Int = 18_000,
        rogueTournWeeklyCurrent: Int? = nil,
        rogueTournWeeklyMax: Int? = nil,
        acceptedExpeditionNum: Int = 0,
        totalExpeditionNum: Int = 4,
        hasSigned: Bool? = nil,
        isFromNativeWidget: Bool = true
    ) {
        self.accountID = accountID
        self.region = region
        self.roleUID = roleUID
        self.roleNickname = roleNickname
        self.fetchedAt = fetchedAt
        self.currentStamina = currentStamina
        self.maxStamina = max(1, maxStamina)
        self.staminaRecoverySeconds = max(0, staminaRecoverySeconds)
        self.currentReserveStamina = max(0, currentReserveStamina)
        self.isReserveStaminaFull = isReserveStaminaFull
        self.currentTrainScore = currentTrainScore
        self.maxTrainScore = max(1, maxTrainScore)
        self.currentRogueScore = currentRogueScore
        self.maxRogueScore = max(1, maxRogueScore)
        self.rogueTournWeeklyCurrent = rogueTournWeeklyCurrent
        self.rogueTournWeeklyMax = rogueTournWeeklyMax
        self.acceptedExpeditionNum = acceptedExpeditionNum
        self.totalExpeditionNum = totalExpeditionNum
        self.hasSigned = hasSigned
        self.isFromNativeWidget = isFromNativeWidget
    }

    public var fullRecoveryDate: Date {
        fetchedAt.addingTimeInterval(TimeInterval(staminaRecoverySeconds))
    }

    public func projectedStamina(at now: Date = Date()) -> Int {
        guard currentStamina < maxStamina else { return currentStamina }
        let remaining = remainingSeconds(at: now)
        if remaining <= 0 {
            return maxStamina
        }
        let missing = Int(ceil(Double(remaining) / Double(Self.secondsPerStamina)))
        return min(maxStamina, max(currentStamina, maxStamina - missing))
    }

    public func remainingSeconds(at now: Date = Date()) -> Int {
        max(0, Int(fullRecoveryDate.timeIntervalSince(now).rounded(.up)))
    }
}

/// 绝区零实时便笺快照（每 6 分钟恢复 1 点电量，上限通常 240）。
public struct ZZZNoteSnapshot: Sendable, Codable, Equatable, Hashable {
    public static let secondsPerEnergy = 360

    public let accountID: UUID
    public let region: AccountRegion
    public let roleUID: String
    public let roleNickname: String
    public let fetchedAt: Date
    public let currentEnergy: Int
    public let maxEnergy: Int
    public let energyRecoverySeconds: Int
    public let currentVitality: Int
    public let maxVitality: Int
    public let vhsSaleState: String?
    public let cardSignState: String?
    public let cafeState: String?
    public let bountyNum: Int?
    public let bountyTotal: Int?
    public let weeklyTaskCurrent: Int?
    public let weeklyTaskMax: Int?
    public let abyssRefreshSeconds: Int?
    public let hasSigned: Bool?
    public let isFromNativeWidget: Bool

    public init(
        accountID: UUID,
        region: AccountRegion,
        roleUID: String,
        roleNickname: String,
        fetchedAt: Date = Date(),
        currentEnergy: Int,
        maxEnergy: Int = 240,
        energyRecoverySeconds: Int,
        currentVitality: Int = 0,
        maxVitality: Int = 400,
        vhsSaleState: String? = nil,
        cardSignState: String? = nil,
        cafeState: String? = nil,
        bountyNum: Int? = nil,
        bountyTotal: Int? = nil,
        weeklyTaskCurrent: Int? = nil,
        weeklyTaskMax: Int? = nil,
        abyssRefreshSeconds: Int? = nil,
        hasSigned: Bool? = nil,
        isFromNativeWidget: Bool = true
    ) {
        self.accountID = accountID
        self.region = region
        self.roleUID = roleUID
        self.roleNickname = roleNickname
        self.fetchedAt = fetchedAt
        self.currentEnergy = currentEnergy
        self.maxEnergy = max(1, maxEnergy)
        self.energyRecoverySeconds = max(0, energyRecoverySeconds)
        self.currentVitality = currentVitality
        self.maxVitality = max(1, maxVitality)
        self.vhsSaleState = vhsSaleState
        self.cardSignState = cardSignState
        self.cafeState = cafeState
        self.bountyNum = bountyNum
        self.bountyTotal = bountyTotal
        self.weeklyTaskCurrent = weeklyTaskCurrent
        self.weeklyTaskMax = weeklyTaskMax
        self.abyssRefreshSeconds = abyssRefreshSeconds
        self.hasSigned = hasSigned
        self.isFromNativeWidget = isFromNativeWidget
    }

    public var fullRecoveryDate: Date {
        fetchedAt.addingTimeInterval(TimeInterval(energyRecoverySeconds))
    }

    public func projectedEnergy(at now: Date = Date()) -> Int {
        guard currentEnergy < maxEnergy else { return currentEnergy }
        let remaining = remainingSeconds(at: now)
        if remaining <= 0 {
            return maxEnergy
        }
        let missing = Int(ceil(Double(remaining) / Double(Self.secondsPerEnergy)))
        return min(maxEnergy, max(currentEnergy, maxEnergy - missing))
    }

    public func remainingSeconds(at now: Date = Date()) -> Int {
        max(0, Int(fullRecoveryDate.timeIntervalSince(now).rounded(.up)))
    }

    public var isVHSSaleDone: Bool {
        vhsSaleState == "SaleStateDone" || vhsSaleState == "SaleStateDoing"
    }

    public var isCardSignDone: Bool {
        cardSignState == "CardSignDone"
    }
}

/// 三游戏实时便笺标签联合体：保留每款游戏独立领域模型，同时为缓存与多游戏小组件提供只读摘要投影。
public enum GameNoteSnapshot: Sendable, Codable, Equatable, Hashable, Identifiable {
    case genshin(GenshinNoteSnapshot)
    case starRail(StarRailNoteSnapshot)
    case zzz(ZZZNoteSnapshot)

    public static func cacheKey(game: GameID, uid: String) -> String {
        "\(game.rawValue):\(uid)"
    }

    public var id: String {
        Self.cacheKey(game: game, uid: roleUID)
    }

    public var game: GameID {
        switch self {
        case .genshin: .genshin
        case .starRail: .starRail
        case .zzz: .zzz
        }
    }

    public var accountID: UUID {
        switch self {
        case .genshin(let s): s.accountID
        case .starRail(let s): s.accountID
        case .zzz(let s): s.accountID
        }
    }

    public var region: AccountRegion {
        switch self {
        case .genshin(let s): s.region
        case .starRail(let s): s.region
        case .zzz(let s): s.region
        }
    }

    public var roleUID: String {
        switch self {
        case .genshin(let s): s.roleUID
        case .starRail(let s): s.roleUID
        case .zzz(let s): s.roleUID
        }
    }

    public var roleNickname: String {
        switch self {
        case .genshin(let s): s.roleNickname
        case .starRail(let s): s.roleNickname
        case .zzz(let s): s.roleNickname
        }
    }

    public var fetchedAt: Date {
        switch self {
        case .genshin(let s): s.fetchedAt
        case .starRail(let s): s.fetchedAt
        case .zzz(let s): s.fetchedAt
        }
    }

    public var isFromNativeWidget: Bool {
        switch self {
        case .genshin(let s): s.isFromNativeWidget
        case .starRail(let s): s.isFromNativeWidget
        case .zzz(let s): s.isFromNativeWidget
        }
    }

    public var maxPrimaryValue: Int {
        switch self {
        case .genshin(let s): s.maxResin
        case .starRail(let s): s.maxStamina
        case .zzz(let s): s.maxEnergy
        }
    }

    public var fullRecoveryDate: Date {
        switch self {
        case .genshin(let s): s.fullRecoveryDate
        case .starRail(let s): s.fullRecoveryDate
        case .zzz(let s): s.fullRecoveryDate
        }
    }

    public func projectedPrimaryValue(at now: Date = Date()) -> Int {
        switch self {
        case .genshin(let s): s.projectedResin(at: now)
        case .starRail(let s): s.projectedStamina(at: now)
        case .zzz(let s): s.projectedEnergy(at: now)
        }
    }

    public func remainingSeconds(at now: Date = Date()) -> Int {
        switch self {
        case .genshin(let s): s.remainingSeconds(at: now)
        case .starRail(let s): s.remainingSeconds(at: now)
        case .zzz(let s): s.remainingSeconds(at: now)
        }
    }

    public func progressRatio(at now: Date = Date()) -> Double {
        let current = projectedPrimaryValue(at: now)
        return min(1.0, max(0.0, Double(current) / Double(max(1, maxPrimaryValue))))
    }

    public func isFull(at now: Date = Date()) -> Bool {
        projectedPrimaryValue(at: now) >= maxPrimaryValue || remainingSeconds(at: now) <= 0
    }
}
