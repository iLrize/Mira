import MiraDomain
import MiraUI
import SwiftUI

struct ZZZGachaDetailView: View {
    @Binding var selectedPool: ZZZPool
    let poolStripItems: [GachaPoolStripItem]
    let summary: ZZZPoolSummary?
    @Binding var expandedEntryIDs: Set<String>
    let onPoolChanged: @MainActor () async -> Void
    let onRequestSync: () -> Void
    let onRequestImport: () -> Void

    private var poolTitle: String {
        switch selectedPool {
        case .exclusive: String(localized: .poolZzzExclusive)
        case .wEngine: String(localized: .poolZzzWengine)
        case .bangboo: String(localized: .poolZzzBangboo)
        case .standard: String(localized: .poolZzzStable)
        }
    }

    var body: some View {
        let tint = MiraSemanticColor.gameAccent(for: .zzz)

        VStack(spacing: MiraSpacing.medium) {
            GachaPoolStripView(
                items: poolStripItems,
                selectedID: selectedPool.rawValue,
                tint: tint
            ) { poolID in
                if let next = ZZZPool(rawValue: poolID), next != selectedPool {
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
                    avgCost: summary.averageSRankCost,
                    avgUPCost: summary.averageUPCost,
                    upWinRate: summary.upWinRate,
                    totalPulls: summary.totalPulls,
                    topCount: summary.sRankEntries.count,
                    topLabel: String(localized: .gachaRankS),
                    minCost: summary.minPullCost,
                    maxCost: summary.maxPullCost
                )

                GachaPullDistributionChartCard(
                    entries: makeChartPoints(from: summary.sRankEntries),
                    hardPity: summary.hardPity,
                    softPityStart: summary.softPityStart,
                    avgCost: summary.averageSRankCost
                )
                .equatable()

                GachaTimelineCard(
                    sectionTitle: String(localized: .gachaHistorySRank),
                    emptyText: String(localized: .gachaEmptySRank),
                    poolTitle: poolTitle,
                    topLabel: String(localized: .gachaRankS),
                    midLabel: String(localized: .gachaRankA),
                    baseLabel: String(localized: .gachaRankB),
                    currentPity: summary.currentPity,
                    hardPity: summary.hardPity,
                    softPityStart: summary.softPityStart,
                    tint: tint,
                    activeCycleItems: mapCycleItems(summary.currentCycleRecords),
                    entries: summary.sRankEntries.map { entry in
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
                                rankLabel: rankLabel(for: $0.rank),
                                bucket: bucket(for: $0.rank),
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

    private func mapCycleItems(_ records: [ZZZGachaRecord]) -> [GachaCycleDetailItem] {
        records.map {
            GachaCycleDetailItem(
                id: $0.recordID,
                name: $0.name,
                itemType: $0.itemType,
                rankLabel: rankLabel(for: $0.rank),
                isTopRarity: $0.rank == .s,
                isMidRarity: $0.rank == .a,
                time: $0.time
            )
        }
    }

    private func rankLabel(for rank: ZZZRank) -> String {
        switch rank {
        case .s: String(localized: .gachaRankS)
        case .a: String(localized: .gachaRankA)
        case .b: String(localized: .gachaRankB)
        }
    }

    private func makeChartPoints(from reversedEntries: [ZZZSRankEntry]) -> [GachaChartPoint] {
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

    private func bucket(for rank: ZZZRank) -> GachaRecordDisplayItem.RarityBucket {
        switch rank {
        case .s: .top
        case .a: .mid
        case .b: .base
        }
    }
}
