import Foundation
import MiraDomain

public final class DemoNotesService: NotesServing, Sendable {
    public init() {}

    public func fetchNote(for role: GameRole, session: AccountSession) async throws -> GameNoteSnapshot {
        try await Task.sleep(for: .milliseconds(180))
        let now = Date()
        switch role.game {
        case .genshin:
            return .genshin(
                GenshinNoteSnapshot(
                    accountID: role.accountID,
                    region: role.accountRegion,
                    roleUID: role.uid,
                    roleNickname: role.nickname,
                    fetchedAt: now,
                    currentResin: 168,
                    maxResin: 200,
                    resinRecoverySeconds: 32 * GenshinNoteSnapshot.secondsPerResin - 120,
                    finishedTaskNum: 4,
                    totalTaskNum: 4,
                    isExtraTaskRewardReceived: true,
                    currentHomeCoin: 1_840,
                    maxHomeCoin: 2_400,
                    currentExpeditionNum: 5,
                    maxExpeditionNum: 5,
                    hasSigned: true,
                    weekActiveCurrent: 3,
                    weekActiveTotal: 5,
                    isFromNativeWidget: true
                )
            )

        case .starRail:
            return .starRail(
                StarRailNoteSnapshot(
                    accountID: role.accountID,
                    region: role.accountRegion,
                    roleUID: role.uid,
                    roleNickname: role.nickname,
                    fetchedAt: now,
                    currentStamina: 248,
                    maxStamina: 300,
                    staminaRecoverySeconds: 52 * StarRailNoteSnapshot.secondsPerStamina - 90,
                    currentReserveStamina: 1_240,
                    isReserveStaminaFull: false,
                    currentTrainScore: 500,
                    maxTrainScore: 500,
                    currentRogueScore: 14_000,
                    maxRogueScore: 18_000,
                    rogueTournWeeklyCurrent: 14_000,
                    rogueTournWeeklyMax: 14_000,
                    acceptedExpeditionNum: 4,
                    totalExpeditionNum: 4,
                    hasSigned: true,
                    isFromNativeWidget: true
                )
            )

        case .zzz:
            return .zzz(
                ZZZNoteSnapshot(
                    accountID: role.accountID,
                    region: role.accountRegion,
                    roleUID: role.uid,
                    roleNickname: role.nickname,
                    fetchedAt: now,
                    currentEnergy: 196,
                    maxEnergy: 240,
                    energyRecoverySeconds: 44 * ZZZNoteSnapshot.secondsPerEnergy - 60,
                    currentVitality: 400,
                    maxVitality: 400,
                    vhsSaleState: "SaleStateDone",
                    cardSignState: "CardSignNo",
                    cafeState: "CafeStateDone",
                    bountyNum: 3,
                    bountyTotal: 4,
                    weeklyTaskCurrent: 900,
                    weeklyTaskMax: 1_200,
                    abyssRefreshSeconds: 4 * 86_400,
                    hasSigned: false,
                    isFromNativeWidget: true
                )
            )

        default:
            throw MiraError.noGameRole
        }
    }
}
