import Foundation
import MiraDomain

public nonisolated struct GenshinFiveStarEntry: Sendable, Identifiable, Equatable {
    public var id: String { record.recordID }
    public let record: GenshinGachaRecord
    public let pullCost: Int
    public let isStandard: Bool
    public let cycleRecords: [GenshinGachaRecord]
}

public nonisolated struct GenshinPoolSummary: Sendable, Equatable {
    public let pool: GenshinPool
    public let hardPity: Int
    public let softPityStart: Int
    public let totalPulls: Int
    public let currentPity: Int
    public let currentFourStarPity: Int
    public let fourStarCount: Int
    /// 集录池（500）跨期重置、常驻/新手池无大小保底，均置 `nil`。
    public let nextIsGuaranteed: Bool?
    public let averageFiveStarCost: Double?
    public let averageUPCost: Double?
    public let upWinRate: Double?
    public let minPullCost: Int?
    public let maxPullCost: Int?
    public let currentCycleRecords: [GenshinGachaRecord]
    public let fiveStarEntries: [GenshinFiveStarEntry]
    public let allRecordsReversed: [GenshinGachaRecord]
}

/// 原神保底分析器：合并 301/400 角色池，302 武器池不推断定轨，500 集录池不跨期继承。
public nonisolated enum GenshinPityAnalyzer {
    @concurrent
    public static func analyze(
        pool: GenshinPool,
        orderedRecords: [GenshinGachaRecord],
        catalog: StandardPoolCatalog
    ) async -> GenshinPoolSummary {
        let hardPity = pool == .weapon ? 80 : 90
        let softPityStart = pool == .weapon ? 63 : 74
        let tracksGuarantee = pool == .character || pool == .weapon

        var pityCounter = 0
        var fourStarPity = 0
        var fourStarCount = 0
        var totalCost = 0
        var isGuaranteed = false
        var smallPityTotal = 0
        var smallPityWon = 0
        var upCount = 0
        var currentCycle: [GenshinGachaRecord] = []
        var entries: [GenshinFiveStarEntry] = []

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
            case .character:
                isStandard = catalog.genshinStandardCharacterNames.contains(record.name)
            case .weapon:
                isStandard = catalog.genshinStandardWeaponNames.contains(record.name)
            case .chronicled, .standard, .novice:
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
                GenshinFiveStarEntry(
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

        return GenshinPoolSummary(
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
