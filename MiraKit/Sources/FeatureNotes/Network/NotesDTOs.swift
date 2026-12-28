import Foundation
import MiraDomain

/// 兼容服务端同名字段在 CN/OS 或 Widget/H5 之间以数字或字符串返回的宽容整型解码器。
nonisolated struct FlexibleNoteInt: Decodable, Sendable {
    let value: Int

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            self.value = intVal
        } else if let strVal = try? container.decode(String.self), let parsed = Int(strVal) {
            self.value = parsed
        } else {
            self.value = 0
        }
    }
}

// MARK: - CN 原神（widget/v2 & dailyNote 共用解码）

nonisolated struct CNGenshinNoteDTO: Decodable, Sendable {
    struct WeekActive: Decodable, Sendable {
        let progressCurrent: Int?
        let progressTotal: Int?

        enum CodingKeys: String, CodingKey {
            case progressCurrent = "progress_current"
            case progressTotal = "progress_total"
        }
    }

    let currentResin: FlexibleNoteInt?
    let maxResin: FlexibleNoteInt?
    let resinRecoveryTime: FlexibleNoteInt?
    let finishedTaskNum: Int?
    let totalTaskNum: Int?
    let isExtraTaskRewardReceived: Bool?
    let currentHomeCoin: Int?
    let maxHomeCoin: Int?
    let currentExpeditionNum: Int?
    let maxExpeditionNum: Int?
    let hasSigned: Bool?
    let weekActiveProgress: WeekActive?

    enum CodingKeys: String, CodingKey {
        case currentResin = "current_resin"
        case maxResin = "max_resin"
        case resinRecoveryTime = "resin_recovery_time"
        case finishedTaskNum = "finished_task_num"
        case totalTaskNum = "total_task_num"
        case isExtraTaskRewardReceived = "is_extra_task_reward_received"
        case currentHomeCoin = "current_home_coin"
        case maxHomeCoin = "max_home_coin"
        case currentExpeditionNum = "current_expedition_num"
        case maxExpeditionNum = "max_expedition_num"
        case hasSigned = "has_signed"
        case weekActiveProgress = "week_active_progress"
    }

    func toDomain(role: GameRole, fetchedAt: Date = Date(), isNative: Bool) -> GenshinNoteSnapshot {
        GenshinNoteSnapshot(
            accountID: role.accountID,
            region: role.accountRegion,
            roleUID: role.uid,
            roleNickname: role.nickname,
            fetchedAt: fetchedAt,
            currentResin: currentResin?.value ?? 0,
            maxResin: max(1, maxResin?.value ?? 200),
            resinRecoverySeconds: resinRecoveryTime?.value ?? 0,
            finishedTaskNum: finishedTaskNum ?? 0,
            totalTaskNum: totalTaskNum ?? 4,
            isExtraTaskRewardReceived: isExtraTaskRewardReceived ?? false,
            currentHomeCoin: currentHomeCoin ?? 0,
            maxHomeCoin: max(1, maxHomeCoin ?? 2_400),
            currentExpeditionNum: currentExpeditionNum ?? 0,
            maxExpeditionNum: maxExpeditionNum ?? 5,
            hasSigned: hasSigned,
            weekActiveCurrent: weekActiveProgress?.progressCurrent,
            weekActiveTotal: weekActiveProgress?.progressTotal,
            isFromNativeWidget: isNative
        )
    }
}

// MARK: - CN 星穹铁道（hkrpg/aapi/widget & hkrpg/api/note 共用解码）

nonisolated struct CNStarRailNoteDTO: Decodable, Sendable {
    let currentStamina: FlexibleNoteInt?
    let maxStamina: FlexibleNoteInt?
    let staminaRecoverTime: FlexibleNoteInt?
    let currentReserveStamina: FlexibleNoteInt?
    let isReserveStaminaFull: Bool?
    let currentTrainScore: Int?
    let maxTrainScore: Int?
    let currentRogueScore: Int?
    let maxRogueScore: Int?
    let rogueTournWeeklyCur: Int?
    let rogueTournWeeklyMax: Int?
    let acceptedExpeditionNum: Int?
    let totalExpeditionNum: Int?
    let hasSigned: Bool?

    enum CodingKeys: String, CodingKey {
        case currentStamina = "current_stamina"
        case maxStamina = "max_stamina"
        case staminaRecoverTime = "stamina_recover_time"
        case currentReserveStamina = "current_reserve_stamina"
        case isReserveStaminaFull = "is_reserve_stamina_full"
        case currentTrainScore = "current_train_score"
        case maxTrainScore = "max_train_score"
        case currentRogueScore = "current_rogue_score"
        case maxRogueScore = "max_rogue_score"
        case rogueTournWeeklyCur = "rogue_tourn_weekly_cur"
        case rogueTournWeeklyMax = "rogue_tourn_weekly_max"
        case acceptedExpeditionNum = "accepted_expedition_num"
        case totalExpeditionNum = "total_expedition_num"
        case hasSigned = "has_signed"
    }

    func toDomain(role: GameRole, fetchedAt: Date = Date(), isNative: Bool) -> StarRailNoteSnapshot {
        StarRailNoteSnapshot(
            accountID: role.accountID,
            region: role.accountRegion,
            roleUID: role.uid,
            roleNickname: role.nickname,
            fetchedAt: fetchedAt,
            currentStamina: currentStamina?.value ?? 0,
            maxStamina: max(1, maxStamina?.value ?? 300),
            staminaRecoverySeconds: staminaRecoverTime?.value ?? 0,
            currentReserveStamina: currentReserveStamina?.value ?? 0,
            isReserveStaminaFull: isReserveStaminaFull ?? false,
            currentTrainScore: currentTrainScore ?? 0,
            maxTrainScore: max(1, maxTrainScore ?? 500),
            currentRogueScore: currentRogueScore ?? 0,
            maxRogueScore: max(1, maxRogueScore ?? 18_000),
            rogueTournWeeklyCurrent: rogueTournWeeklyCur,
            rogueTournWeeklyMax: rogueTournWeeklyMax,
            acceptedExpeditionNum: acceptedExpeditionNum ?? 0,
            totalExpeditionNum: totalExpeditionNum ?? 4,
            hasSigned: hasSigned,
            isFromNativeWidget: isNative
        )
    }
}

// MARK: - CN & OS 绝区零（zzz/widget、zzz/note、nap_widget 共用解码）

nonisolated struct CNZZZNoteDTO: Decodable, Sendable {
    struct Progress: Decodable, Sendable {
        let current: Int?
        let max: Int?
    }

    struct Energy: Decodable, Sendable {
        let progress: Progress?
        let restore: FlexibleNoteInt?
    }

    struct VHSSale: Decodable, Sendable {
        let saleState: String?

        enum CodingKeys: String, CodingKey {
            case saleState = "sale_state"
        }
    }

    struct BountyCommission: Decodable, Sendable {
        let num: Int?
        let total: Int?
    }

    struct WeeklyTask: Decodable, Sendable {
        let curPoint: Int?
        let maxPoint: Int?

        enum CodingKeys: String, CodingKey {
            case curPoint = "cur_point"
            case maxPoint = "max_point"
        }
    }

    let energy: Energy?
    let vitality: Progress?
    let vhsSale: VHSSale?
    let cardSign: String?
    let cafeState: String?
    let bountyCommission: BountyCommission?
    let s2BountyCommission: BountyCommission?
    let weeklyTask: WeeklyTask?
    let abyssRefresh: FlexibleNoteInt?
    let hasSigned: Bool?

    enum CodingKeys: String, CodingKey {
        case energy
        case vitality
        case vhsSale = "vhs_sale"
        case cardSign = "card_sign"
        case cafeState = "cafe_state"
        case bountyCommission = "bounty_commission"
        case s2BountyCommission = "s2_bounty_commission"
        case weeklyTask = "weekly_task"
        case abyssRefresh = "abyss_refresh"
        case hasSigned = "has_signed"
    }

    func toDomain(role: GameRole, fetchedAt: Date = Date(), isNative: Bool) -> ZZZNoteSnapshot {
        let bounty = s2BountyCommission ?? bountyCommission
        return ZZZNoteSnapshot(
            accountID: role.accountID,
            region: role.accountRegion,
            roleUID: role.uid,
            roleNickname: role.nickname,
            fetchedAt: fetchedAt,
            currentEnergy: energy?.progress?.current ?? 0,
            maxEnergy: max(1, energy?.progress?.max ?? 240),
            energyRecoverySeconds: energy?.restore?.value ?? 0,
            currentVitality: vitality?.current ?? 0,
            maxVitality: max(1, vitality?.max ?? 400),
            vhsSaleState: vhsSale?.saleState,
            cardSignState: cardSign,
            cafeState: cafeState,
            bountyNum: bounty?.num,
            bountyTotal: bounty?.total,
            weeklyTaskCurrent: weeklyTask?.curPoint,
            weeklyTaskMax: weeklyTask?.maxPoint,
            abyssRefreshSeconds: abyssRefresh?.value,
            hasSigned: hasSigned,
            isFromNativeWidget: isNative
        )
    }
}

// MARK: - OS 原神 V2 & OS 星穹铁道小组件解码

nonisolated struct OSGenshinWidgetV2DTO: Decodable, Sendable {
    struct Metric: Decodable, Sendable {
        let currentVal: FlexibleNoteInt?
        let maxVal: FlexibleNoteInt?
        let recoveryTime: FlexibleNoteInt?

        enum CodingKeys: String, CodingKey {
            case currentVal = "current_val"
            case maxVal = "max_val"
            case recoveryTime = "recovery_time"
        }
    }

    let resin: Metric?
    let homeCoin: Metric?

    enum CodingKeys: String, CodingKey {
        case resin
        case homeCoin = "home_coin"
    }

    func toDomain(role: GameRole, fetchedAt: Date = Date()) -> GenshinNoteSnapshot {
        GenshinNoteSnapshot(
            accountID: role.accountID,
            region: role.accountRegion,
            roleUID: role.uid,
            roleNickname: role.nickname,
            fetchedAt: fetchedAt,
            currentResin: resin?.currentVal?.value ?? 0,
            maxResin: max(1, resin?.maxVal?.value ?? 200),
            resinRecoverySeconds: resin?.recoveryTime?.value ?? 0,
            currentHomeCoin: homeCoin?.currentVal?.value ?? 0,
            maxHomeCoin: max(1, homeCoin?.maxVal?.value ?? 2_400),
            isFromNativeWidget: true
        )
    }
}

nonisolated struct OSStarRailWidgetDTO: Decodable, Sendable {
    struct Rogue: Decodable, Sendable {
        let currentRogueScore: Int?
        let maxRogueScore: Int?

        enum CodingKeys: String, CodingKey {
            case currentRogueScore = "current_rogue_score"
            case maxRogueScore = "max_rogue_score"
        }
    }

    let currentStamina: FlexibleNoteInt?
    let maxStamina: FlexibleNoteInt?
    let staminaRecoverTime: FlexibleNoteInt?
    let currentReserveStamina: FlexibleNoteInt?
    let isReserveStaminaFull: Bool?
    let currentTrainScore: Int?
    let maxTrainScore: Int?
    let acceptedExpeditionNum: Int?
    let totalExpeditionNum: Int?
    let rogue: Rogue?

    enum CodingKeys: String, CodingKey {
        case currentStamina = "current_stamina"
        case maxStamina = "max_stamina"
        case staminaRecoverTime = "stamina_recover_time"
        case currentReserveStamina = "current_reserve_stamina"
        case isReserveStaminaFull = "is_reserve_stamina_full"
        case currentTrainScore = "current_train_score"
        case maxTrainScore = "max_train_score"
        case acceptedExpeditionNum = "accepted_expedition_num"
        case totalExpeditionNum = "total_expedition_num"
        case rogue
    }

    func toDomain(role: GameRole, fetchedAt: Date = Date()) -> StarRailNoteSnapshot {
        StarRailNoteSnapshot(
            accountID: role.accountID,
            region: role.accountRegion,
            roleUID: role.uid,
            roleNickname: role.nickname,
            fetchedAt: fetchedAt,
            currentStamina: currentStamina?.value ?? 0,
            maxStamina: max(1, maxStamina?.value ?? 300),
            staminaRecoverySeconds: staminaRecoverTime?.value ?? 0,
            currentReserveStamina: currentReserveStamina?.value ?? 0,
            isReserveStaminaFull: isReserveStaminaFull ?? false,
            currentTrainScore: currentTrainScore ?? 0,
            maxTrainScore: max(1, maxTrainScore ?? 500),
            currentRogueScore: rogue?.currentRogueScore ?? 0,
            maxRogueScore: max(1, rogue?.maxRogueScore ?? 18_000),
            acceptedExpeditionNum: acceptedExpeditionNum ?? 0,
            totalExpeditionNum: totalExpeditionNum ?? 4,
            isFromNativeWidget: true
        )
    }
}
