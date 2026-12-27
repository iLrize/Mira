import Foundation
import MiraDomain

public nonisolated struct ZZZSRankEntry: Sendable, Identifiable, Equatable {
    public var id: String { record.recordID }
    public let record: ZZZGachaRecord
    public let pullCost: Int
    public let isStandard: Bool
    public let cycleRecords: [ZZZGachaRecord]
}

public nonisolated struct ZZZPoolSummary: Sendable, Equatable {
    public let pool: ZZZPool
    public let hardPity: Int
    public let softPityStart: Int
    public let totalPulls: Int
    public let currentPity: Int
    public let currentARankPity: Int
    public let aRankCount: Int
    /// 邦布频段（100% 定向）与常驻频段无歪池机制，此处为 `nil`。
    public let nextIsGuaranteed: Bool?
    public let averageSRankCost: Double?
    public let averageUPCost: Double?
    public let upWinRate: Double?
    public let minPullCost: Int?
    public let maxPullCost: Int?
    public let currentCycleRecords: [ZZZGachaRecord]
    public let sRankEntries: [ZZZSRankEntry]
    public let allRecordsReversed: [ZZZGachaRecord]
}

/// 绝区零保底分析器：以 `rank == .s`（原始值 `4`）判 S 级，邦布频段（`5`）100% 定向不计 UP 胜率。
public nonisolated enum ZZZPityAnalyzer {
    @concurrent
    public static func analyze(
        pool: ZZZPool,
        orderedRecords: [ZZZGachaRecord],
        catalog: StandardPoolCatalog
    ) async -> ZZZPoolSummary {
        let hardPity = (pool == .wEngine || pool == .bangboo) ? 80 : 90
        let softPityStart = (pool == .wEngine || pool == .bangboo) ? 65 : 74
        let tracksGuarantee = pool == .exclusive || pool == .wEngine

        var pityCounter = 0
        var aRankPity = 0
        var aRankCount = 0
        var totalCost = 0
        var isGuaranteed = false
        var smallPityTotal = 0
        var smallPityWon = 0
        var upCount = 0
        var currentCycle: [ZZZGachaRecord] = []
        var entries: [ZZZSRankEntry] = []

        for record in orderedRecords {
            pityCounter += 1
            currentCycle.append(record)

            switch record.rank {
            case .b:
                aRankPity += 1
                continue
            case .a:
                aRankCount += 1
                aRankPity = 0
                continue
            case .s:
                aRankPity = 0
            }

            let isStandard: Bool
            switch pool {
            case .exclusive:
                isStandard = catalog.zzzStandardAgentNames.contains(record.name)
            case .wEngine:
                isStandard = catalog.zzzStandardWEngineNames.contains(record.name)
            case .bangboo, .standard:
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
                ZZZSRankEntry(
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

        return ZZZPoolSummary(
            pool: pool,
            hardPity: hardPity,
            softPityStart: softPityStart,
            totalPulls: orderedRecords.count,
            currentPity: pityCounter,
            currentARankPity: aRankPity,
            aRankCount: aRankCount,
            nextIsGuaranteed: tracksGuarantee ? isGuaranteed : nil,
            averageSRankCost: avgCost,
            averageUPCost: avgUPCost,
            upWinRate: winRate,
            minPullCost: costs.min(),
            maxPullCost: costs.max(),
            currentCycleRecords: currentCycle.reversed(),
            sRankEntries: entries.reversed(),
            allRecordsReversed: orderedRecords.reversed()
        )
    }
}
