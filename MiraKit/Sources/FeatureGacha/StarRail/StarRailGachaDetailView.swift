import MiraDomain
import MiraUI
import SwiftUI

struct StarRailGachaDetailView: View {
    @Binding var selectedPool: StarRailPool
    let poolStripItems: [GachaPoolStripItem]
    let summary: StarRailPoolSummary?
    @Binding var expandedEntryIDs: Set<String>
    let onPoolChanged: @MainActor () async -> Void
    let onRequestSync: () -> Void
    let onRequestImport: () -> Void

    private var poolTitle: String {
        switch selectedPool {
        case .character: String(localized: .poolStarrailCharacter)
        case .lightCone: String(localized: .poolStarrailLightcone)
        case .collabCharacter: String(localized: .poolStarrailCollabCharacter)
        case .collabLightCone: String(localized: .poolStarrailCollabLightcone)
        case .standard: String(localized: .poolStarrailStandard)
        case .novice: String(localized: .poolStarrailDeparture)
        }
    }

    var body: some View {
        let tint = MiraSemanticColor.gameAccent(for: .starRail)

        VStack(spacing: MiraSpacing.medium) {
            GachaPoolStripView(
                items: poolStripItems,
                selectedID: selectedPool.rawValue,
                tint: tint
            ) { poolID in
                if let next = StarRailPool(rawValue: poolID), next != selectedPool {
                    selectedPool = next
                    expandedEntryIDs.removeAll()
                    Task { await onPoolChanged() }
                }
            }

            if let summary, summary.totalPulls > 0 {
                GachaPityCardView(
                    current: summary.currentPity,
                    hardPity: summary.hardPity,
                    softPity: summary.softPityStart,
                    guaranteed: summary.nextIsGuaranteed,
                    tint: tint
                )

                GachaStatsPanelView(
                    tracksGuarantee: summary.nextIsGuaranteed != nil,
                    avgCost: summary.averageFiveStarCost,
                    avgUPCost: summary.averageUPCost,
                    upWinRate: summary.upWinRate,
                    totalPulls: summary.totalPulls,
                    topCount: summary.fiveStarEntries.count,
                    topLabel: "5★",
                    minCost: summary.minPullCost,
                    maxCost: summary.maxPullCost
                )

                GachaPullDistributionChartCard(
                    entries: makeChartPoints(from: summary.fiveStarEntries),
                    hardPity: summary.hardPity,
                    softPityStart: summary.softPityStart,
                    avgCost: summary.averageFiveStarCost
                )
                .equatable()

                GachaTimelineCard(
                    sectionTitle: String(localized: .gachaHistoryFiveStar),
                    emptyText: String(localized: .gachaEmptyFiveStar),
                    poolTitle: poolTitle,
                    topLabel: "5★",
                    midLabel: "4★",
                    baseLabel: "3★",
                    currentPity: summary.currentPity,
                    hardPity: summary.hardPity,
                    softPityStart: summary.softPityStart,
                    tint: tint,
                    activeCycleItems: mapCycleItems(summary.currentCycleRecords),
                    entries: summary.fiveStarEntries.map { entry in
                        GachaTimelineEntryDisplay(
                            id: entry.id,
                            name: entry.record.name,
                            dateText: String(entry.record.time.prefix(10)),
                            pullCost: entry.pullCost,
                            isStandard: entry.isStandard,
                            cycleItems: mapCycleItems(entry.cycleRecords)
                        )
                    },
                    totalRecordCount: summary.allRecordsReversed.count,
                    loadAllRecords: {
                        summary.allRecordsReversed.map {
                            GachaRecordDisplayItem(
                                id: $0.recordID,
                                name: $0.name,
                                itemType: $0.itemType,
                                rankLabel: "\($0.rarity.rawValue)★",
                                bucket: bucket(for: $0.rarity),
                                time: $0.time
                            )
                        }
                    },
                    expandedEntryIDs: $expandedEntryIDs
                )
            } else {
                GachaEmptyCardView(onSync: onRequestSync, onImport: onRequestImport)
            }
        }
    }

    private func mapCycleItems(_ records: [StarRailGachaRecord]) -> [GachaCycleDetailItem] {
        records.map {
            GachaCycleDetailItem(
                id: $0.recordID,
                name: $0.name,
                itemType: $0.itemType,
                rankLabel: "\($0.rarity.rawValue)★",
                isTopRarity: $0.rarity == .fiveStar,
                isMidRarity: $0.rarity == .fourStar,
                time: $0.time
            )
        }
    }

    private func makeChartPoints(from reversedEntries: [StarRailFiveStarEntry]) -> [GachaChartPoint] {
        reversedEntries.reversed().enumerated().map { offset, entry in
            GachaChartPoint(
                id: entry.id,
                order: offset + 1,
                name: entry.record.name,
                pullCost: entry.pullCost,
                isStandard: entry.isStandard
            )
        }
    }

    private func bucket(for rarity: StarRailRarity) -> GachaRecordDisplayItem.RarityBucket {
        switch rarity {
        case .fiveStar: .top
        case .fourStar: .mid
        case .threeStar: .base
        }
    }
}
