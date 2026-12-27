import Foundation
import MiraUI
import SwiftUI

nonisolated struct GachaCycleDetailItem: Identifiable, Sendable {
    let id: String
    let name: String
    let itemType: String
    let rankLabel: String
    let isTopRarity: Bool
    let isMidRarity: Bool
    let time: String
}

nonisolated struct GachaTimelineEntryDisplay: Identifiable, Sendable {
    let id: String
    let name: String
    let dateText: String
    let pullCost: Int
    let isStandard: Bool
    let cycleItems: [GachaCycleDetailItem]
}

struct GachaTimelineCard: View {
    let sectionTitle: String
    let emptyText: String
    let poolTitle: String
    let topLabel: String
    let midLabel: String
    let baseLabel: String
    let currentPity: Int
    let hardPity: Int
    let softPityStart: Int
    let tint: Color
    let activeCycleItems: [GachaCycleDetailItem]
    let entries: [GachaTimelineEntryDisplay]
    let totalRecordCount: Int
    let loadAllRecords: () -> [GachaRecordDisplayItem]
    @Binding var expandedEntryIDs: Set<String>

    var body: some View {
        let totalEntries = entries.count

        SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.xSmall) {
                HStack {
                    Text(sectionTitle)
                        .font(.headline)
                    if totalEntries > 0 {
                        Text(verbatim: "\(totalEntries)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    }
                    Spacer()
                    NavigationLink {
                        GachaAllRecordsView(
                            poolTitle: poolTitle,
                            topLabel: topLabel,
                            midLabel: midLabel,
                            baseLabel: baseLabel,
                            totalCount: totalRecordCount,
                            loadRecords: loadAllRecords
                        )
                    } label: {
                        HStack(spacing: 3) {
                            Text(.gachaActionAllRecords)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .font(.caption.weight(.medium))
                    }
                }

                if currentPity > 0 {
                    GachaActiveCycleRow(
                        currentPity: currentPity,
                        hardPity: hardPity,
                        softPityStart: softPityStart,
                        tint: tint,
                        midRarityLabel: midLabel,
                        cycleItems: activeCycleItems,
                        expandedEntryIDs: $expandedEntryIDs
                    )
                    if !entries.isEmpty {
                        Divider().overlay(MiraSurface.hairline)
                    }
                }

                if entries.isEmpty {
                    Text(emptyText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        GachaExpandableTimelineRow(
                            id: entry.id,
                            ordinal: totalEntries - index,
                            name: entry.name,
                            dateText: entry.dateText,
                            pullCost: entry.pullCost,
                            hardPity: hardPity,
                            softPityStart: softPityStart,
                            isStandard: entry.isStandard,
                            tint: tint,
                            midRarityLabel: midLabel,
                            cycleItems: entry.cycleItems,
                            expandedEntryIDs: $expandedEntryIDs
                        )
                        if index + 1 < totalEntries {
                            Divider().overlay(MiraSurface.hairline)
                        }
                    }
                }
            }
        }
    }
}

struct GachaActiveCycleRow: View {
    let currentPity: Int
    let hardPity: Int
    let softPityStart: Int
    let tint: Color
    let midRarityLabel: String
    let cycleItems: [GachaCycleDetailItem]
    @Binding var expandedEntryIDs: Set<String>

    private let rowID = "__active_cycle__"
    @State private var showAllInCycle = false

    private var isExpanded: Bool {
        expandedEntryIDs.contains(rowID)
    }

    var body: some View {
        let highlightedItems = cycleItems.filter(\.isMidRarity)

        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.snappy) {
                    if isExpanded {
                        expandedEntryIDs.remove(rowID)
                    } else {
                        expandedEntryIDs.insert(rowID)
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: MiraSpacing.xSmall) {
                        StatusBadge(
                            String(localized: .gachaCycleRunning),
                            tone: currentPity >= softPityStart ? .warning : .accent)
                        Text(.gachaCycleCurrentPity)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(.gachaPullsCount(currentPity))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(
                                GachaPullPalette.color(
                                    for: currentPity,
                                    hardPity: hardPity,
                                    softPityStart: softPityStart
                                )
                            )
                            .miraMonospacedMetric()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }

                    GeometryReader { proxy in
                        let ratio = min(1.0, max(0.04, CGFloat(currentPity) / CGFloat(max(1, hardPity))))
                        let activeColor = GachaPullPalette.color(
                            for: currentPity,
                            hardPity: hardPity,
                            softPityStart: softPityStart
                        )
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(MiraSurface.elevated)
                            Capsule(style: .continuous)
                                .fill(activeColor.opacity(0.78))
                                .frame(width: proxy.size.width * ratio)
                        }
                    }
                    .frame(height: 6)
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                GachaCycleExpansionBox(
                    items: cycleItems,
                    highlightedItems: highlightedItems,
                    midRarityLabel: midRarityLabel,
                    showAll: $showAllInCycle
                )
            }
        }
    }
}

/// 可展开出金行：首展仅显示 4★/A 级，按需再展开全部 3★/B 级明细。
struct GachaExpandableTimelineRow: View {
    let id: String
    let ordinal: Int
    let name: String
    let dateText: String
    let pullCost: Int
    let hardPity: Int
    let softPityStart: Int
    let isStandard: Bool
    let tint: Color
    let midRarityLabel: String
    let cycleItems: [GachaCycleDetailItem]
    @Binding var expandedEntryIDs: Set<String>

    @State private var showAllInCycle = false

    private var isExpanded: Bool {
        expandedEntryIDs.contains(id)
    }

    var body: some View {
        let highlightedItems = cycleItems.filter { $0.isTopRarity || $0.isMidRarity }

        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.snappy) {
                    if isExpanded {
                        expandedEntryIDs.remove(id)
                    } else {
                        expandedEntryIDs.insert(id)
                    }
                }
            } label: {
                GachaPullTimelineRow(
                    ordinal: ordinal,
                    name: name,
                    dateText: dateText,
                    pullCost: pullCost,
                    hardPity: hardPity,
                    softPityStart: softPityStart,
                    isStandard: isStandard,
                    isExpanded: isExpanded,
                    tint: tint
                )
            }
            .buttonStyle(.plain)

            if isExpanded {
                GachaCycleExpansionBox(
                    items: cycleItems,
                    highlightedItems: highlightedItems,
                    midRarityLabel: midRarityLabel,
                    showAll: $showAllInCycle
                )
            }
        }
    }
}

private struct GachaCycleExpansionBox: View {
    let items: [GachaCycleDetailItem]
    let highlightedItems: [GachaCycleDetailItem]
    let midRarityLabel: String
    @Binding var showAll: Bool

    var body: some View {
        let visibleItems = showAll ? items : highlightedItems

        VStack(alignment: .leading, spacing: 6) {
            if visibleItems.isEmpty {
                Text(.gachaCycleEmptyRank(midRarityLabel))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(visibleItems) { item in
                    let rarityColor =
                        item.isTopRarity
                        ? GachaPullPalette.rarityTop
                        : (item.isMidRarity ? GachaPullPalette.rarityMid : GachaPullPalette.rarityBase)
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(
                                .caption.weight(item.isTopRarity ? .semibold : (item.isMidRarity ? .medium : .regular))
                            )
                            .foregroundStyle(rarityColor)
                        Text(item.rankLabel)
                            .font(.caption2)
                            .foregroundStyle(rarityColor)
                        Spacer()
                        Text(item.time)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .miraMonospacedMetric()
                    }
                }
            }

            if items.count > highlightedItems.count {
                Button {
                    withAnimation(.snappy) {
                        showAll.toggle()
                    }
                } label: {
                    Text(
                        showAll
                            ? String(localized: .gachaCycleCollapse(midRarityLabel, highlightedItems.count))
                            : String(localized: .gachaCycleExpandAll(items.count))
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(MiraSemanticColor.accent)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .padding(MiraSpacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MiraSurface.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.bottom, 6)
    }
}
