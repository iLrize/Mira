import MiraDomain
import MiraUI
import SwiftUI

nonisolated struct GachaRecordDisplayItem: Identifiable, Hashable, Sendable {
    nonisolated enum RarityBucket: Int, CaseIterable, Identifiable, Sendable {
        case all = 0
        case top = 5
        case mid = 4
        case base = 3

        var id: Int { rawValue }
    }

    let id: String
    let name: String
    let itemType: String
    let rankLabel: String
    let bucket: RarityBucket
    let time: String
}

/// 单卡池全部明细页：使用原生 `List` 复用 + 过滤缓存以支撑数千条记录流畅滚动。
struct GachaAllRecordsView: View {
    let poolTitle: String
    let topLabel: String
    let midLabel: String
    let baseLabel: String
    let totalCount: Int
    let loadRecords: () -> [GachaRecordDisplayItem]

    @State private var allRecords: [GachaRecordDisplayItem] = []
    @State private var filteredRecords: [GachaRecordDisplayItem] = []
    @State private var topCount = 0
    @State private var midCount = 0
    @State private var baseCount = 0
    @State private var selectedBucket: GachaRecordDisplayItem.RarityBucket = .all
    @State private var searchText = ""
    @State private var isSearchPresented = false

    var body: some View {
        List {
            Section {
                rarityFilterStrip
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            Section {
                if filteredRecords.isEmpty {
                    Text(
                        allRecords.isEmpty
                            ? String(localized: .recordsLoading) : String(localized: .recordsEmptyFiltered)
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, MiraSpacing.medium)
                } else {
                    ForEach(filteredRecords) { item in
                        recordRow(item)
                    }
                }
            } header: {
                if !allRecords.isEmpty {
                    Text(.recordsCount(filteredRecords.count))
                        .miraMonospacedMetric()
                }
            }
        }
        #if os(iOS)
            .listStyle(.insetGrouped)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                isPresented: $isSearchPresented,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: String(localized: .recordsSearchPrompt)
            )
        #else
            .searchable(text: $searchText, prompt: String(localized: .recordsSearchPrompt))
        #endif
        .navigationTitle(.recordsNavTitle(poolTitle))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isSearchPresented.toggle()
                } label: {
                    Image(systemName: "magnifyingglass")
                }
            }
        }
        .onAppear {
            if allRecords.isEmpty {
                let loaded = loadRecords()
                allRecords = loaded
                var top = 0
                var mid = 0
                var base = 0
                for item in loaded {
                    switch item.bucket {
                    case .top: top += 1
                    case .mid: mid += 1
                    case .base: base += 1
                    case .all: break
                    }
                }
                topCount = top
                midCount = mid
                baseCount = base
                applyFilter()
            }
        }
        .onChange(of: selectedBucket) { _, _ in
            applyFilter()
        }
        .onChange(of: searchText) { _, _ in
            applyFilter()
        }
    }

    private var rarityFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MiraSpacing.xSmall) {
                filterPill(
                    bucket: .all,
                    title: String(localized: .commonAll),
                    count: allRecords.isEmpty ? totalCount : allRecords.count,
                    dotColor: nil
                )
                filterPill(bucket: .top, title: topLabel, count: topCount, dotColor: GachaPullPalette.rarityTop)
                filterPill(bucket: .mid, title: midLabel, count: midCount, dotColor: GachaPullPalette.rarityMid)
                filterPill(bucket: .base, title: baseLabel, count: baseCount, dotColor: GachaPullPalette.rarityBase)
            }
            .padding(.horizontal, 2)
        }
    }

    private func filterPill(
        bucket: GachaRecordDisplayItem.RarityBucket,
        title: String,
        count: Int,
        dotColor: Color?
    ) -> some View {
        let isSelected = selectedBucket == bucket
        let borderColor = dotColor ?? MiraSemanticColor.accent

        return Button {
            selectedBucket = bucket
        } label: {
            HStack(spacing: 5) {
                if let dotColor {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                Text(verbatim: "\(count)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .miraMonospacedMetric()
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? MiraSurface.card : MiraSurface.elevated)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? borderColor.opacity(0.6) : MiraSurface.hairline,
                        lineWidth: isSelected ? 1.2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func applyFilter() {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if selectedBucket == .all && trimmed.isEmpty {
            filteredRecords = allRecords
            return
        }
        filteredRecords = allRecords.filter { item in
            let matchesBucket = selectedBucket == .all || item.bucket == selectedBucket
            let matchesQuery = trimmed.isEmpty || item.name.localizedCaseInsensitiveContains(trimmed)
            return matchesBucket && matchesQuery
        }
    }

    private func recordRow(_ item: GachaRecordDisplayItem) -> some View {
        let rarityColor = colorForBucket(item.bucket)

        return HStack(spacing: MiraSpacing.xSmall) {
            Text(item.rankLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(rarityColor)
                .frame(minWidth: 28, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(
                        .subheadline.weight(
                            item.bucket == .top ? .semibold : (item.bucket == .mid ? .medium : .regular))
                    )
                    .foregroundStyle(rarityColor)
                    .lineLimit(1)
                if !item.itemType.isEmpty {
                    Text(item.itemType)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 8)

            Text(item.time)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .miraMonospacedMetric()
        }
        .padding(.vertical, 2)
    }

    private func colorForBucket(_ bucket: GachaRecordDisplayItem.RarityBucket) -> Color {
        switch bucket {
        case .top: GachaPullPalette.rarityTop
        case .mid: GachaPullPalette.rarityMid
        case .base: GachaPullPalette.rarityBase
        case .all: .secondary
        }
    }
}
