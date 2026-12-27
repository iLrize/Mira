import Foundation
import MiraDomain

public nonisolated struct StarRailFiveStarEntry: Sendable, Identifiable, Equatable {
    public var id: String { record.recordID }
    public let record: StarRailGachaRecord
    public let pullCost: Int
    public let isStandard: Bool
    public let cycleRecords: [StarRailGachaRecord]
}

public nonisolated struct StarRailPoolSummary: Sendable, Equatable {
    public let pool: StarRailPool
    public let hardPity: Int
    public let softPityStart: Int
    public let totalPulls: Int
    public let currentPity: Int
    public let currentFourStarPity: Int
    public let fourStarCount: Int
    public let nextIsGuaranteed: Bool?
    public let averageFiveStarCost: Double?
    public let averageUPCost: Double?
    public let upWinRate: Double?
    public let minPullCost: Int?
    public let maxPullCost: Int?
    public let currentCycleRecords: [StarRailGachaRecord]
    public let fiveStarEntries: [StarRailFiveStarEntry]
    public let allRecordsReversed: [StarRailGachaRecord]
}

/// 崩坏：星穹铁道独立保底分析器（`hkrpg`），常规池与 3.4+ 联动池 `21`/`22` 保底各自独立计算。
public nonisolated enum StarRailPityAnalyzer {
    @concurrent
    public static func analyze(
        pool: StarRailPool,
        orderedRecords: [StarRailGachaRecord],
        catalog: StandardPoolCatalog
    ) async -> StarRailPoolSummary {
        let isLightCone = pool == .lightCone || pool == .collabLightCone
        let hardPity = isLightCone ? 80 : 90
        let softPityStart = isLightCone ? 66 : 74
        let tracksGuarantee =
            pool == .character || pool == .lightCone || pool == .collabCharacter || pool == .collabLightCone

        var pityCounter = 0
        var fourStarPity = 0
        var fourStarCount = 0
        var totalCost = 0
        var isGuaranteed = false
        var smallPityTotal = 0
        var smallPityWon = 0
        var upCount = 0
        var currentCycle: [StarRailGachaRecord] = []
        var entries: [StarRailFiveStarEntry] = []

        for record in orderedRecords {
            pityCounter += 1
            currentCycle.append(record)

            switch record.rarity {
            case .threeStar:
                fourStarPity += 1
                continue
            case .fourStar:
                fourStarCount += 1
                fourStarPity = 0
                continue
            case .fiveStar:
                fourStarPity = 0
            }

            let isStandard: Bool
            switch pool {
            case .character, .collabCharacter:
                isStandard = catalog.starRailStandardCharacterNames.contains(record.name)
            case .lightCone, .collabLightCone:
                isStandard = catalog.starRailStandardLightConeNames.contains(record.name)
            case .standard, .novice:
                isStandard = false
            }

            if tracksGuarantee {
                if !isStandard {
                    upCount += 1
                }
                if isGuaranteed {
                    isGuaranteed = false
                } else {
                    smallPityTotal += 1
                    if isStandard {
                        isGuaranteed = true
                    } else {
                        smallPityWon += 1
                    }
                }
            }

            totalCost += pityCounter
            entries.append(
                StarRailFiveStarEntry(
                    record: record,
                    pullCost: pityCounter,
                    isStandard: isStandard,
                    cycleRecords: currentCycle.reversed()
                )
            )
            pityCounter = 0
            currentCycle = []
        }

        let avgCost = entries.isEmpty ? nil : Double(totalCost) / Double(entries.count)
        let avgUPCost = (tracksGuarantee && upCount > 0) ? Double(totalCost) / Double(upCount) : nil
        let winRate = smallPityTotal > 0 ? Double(smallPityWon) / Double(smallPityTotal) : nil
        let costs = entries.map(\.pullCost)

        return StarRailPoolSummary(
            pool: pool,
            hardPity: hardPity,
            softPityStart: softPityStart,
            totalPulls: orderedRecords.count,
            currentPity: pityCounter,
            currentFourStarPity: fourStarPity,
            fourStarCount: fourStarCount,
            nextIsGuaranteed: tracksGuarantee ? isGuaranteed : nil,
            averageFiveStarCost: avgCost,
            averageUPCost: avgUPCost,
            upWinRate: winRate,
            minPullCost: costs.min(),
            maxPullCost: costs.max(),
            currentCycleRecords: currentCycle.reversed(),
            fiveStarEntries: entries.reversed(),
            allRecordsReversed: orderedRecords.reversed()
        )
    }
}
