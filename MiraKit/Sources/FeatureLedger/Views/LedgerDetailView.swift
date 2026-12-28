import Foundation
import MiraDomain
import MiraUI
import SwiftUI

public struct LedgerDetailView: View {
    @Bindable var viewModel: LedgerWorkspaceViewModel

    public init(viewModel: LedgerWorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let tint = MiraSemanticColor.gameAccent(for: viewModel.selectedGame)

        ScrollView {
            LazyVStack(spacing: MiraSpacing.medium) {
                if let role = viewModel.currentRole {
                    roleContextHeader(role: role, tint: tint)
                }

                if let error = viewModel.errorPresentation {
                    SurfaceCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(error.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MiraSemanticColor.error)
                                Text(error.message)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(.commonRetry) {
                                Task { await viewModel.refreshCurrentMonth() }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                switch viewModel.availability {
                case .available:
                    if let summary = viewModel.summary {
                        if !summary.optionalMonths.isEmpty {
                            monthSelectorStrip(months: summary.optionalMonths, tint: tint)
                        }

                        overviewCard(summary: summary, tint: tint)

                        if !summary.categories.isEmpty {
                            breakdownCard(categories: summary.categories, tint: tint)
                        }

                        detailListCard(tint: tint)
                    } else if viewModel.isLoadingSummary {
                        SurfaceCard {
                            HStack(spacing: MiraSpacing.small) {
                                ProgressView()
                                Text(.ledgerLoading)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, MiraSpacing.large)
                        }
                    } else {
                        SurfaceCard {
                            VStack(spacing: MiraSpacing.small) {
                                Text(.ledgerEmpty)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Button(.ledgerReload) {
                                    Task { await viewModel.refreshCurrentMonth() }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, MiraSpacing.medium)
                        }
                    }

                case .degraded(let reason, _), .unavailable(let reason, _):
                    SurfaceCard {
                        Text(reason.localizedMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(MiraSpacing.medium)
        }
        .background(MiraSurface.canvas)
        .navigationTitle(DomainDisplayFormatter.ledgerSectionTitle(for: viewModel.selectedGame))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await viewModel.refreshCurrentMonth() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(viewModel.isLoadingSummary)
            }
        }
        .refreshable {
            await viewModel.refreshCurrentMonth()
        }
        .task {
            if viewModel.summary == nil {
                await viewModel.refreshCurrentMonth()
            } else if viewModel.detailEntries.isEmpty {
                await viewModel.loadDetails(reset: true)
            }
        }
    }

    private func roleContextHeader(role: GameRole, tint: Color) -> some View {
        HStack(spacing: MiraSpacing.xSmall) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(tint)
                .frame(width: 3, height: 14)
            Text(role.nickname.isEmpty ? DomainDisplayFormatter.gameName(role.game) : role.nickname)
                .font(.footnote.weight(.medium))
                .lineLimit(1)
            Text(verbatim: "UID \(role.uid)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .miraMonospacedMetric()
            Spacer()
            if !role.regionName.isEmpty {
                Text(role.regionName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }

    private func monthSelectorStrip(months: [String], tint: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MiraSpacing.xSmall) {
                ForEach(months.reversed(), id: \.self) { month in
                    let isSelected = month == viewModel.selectedMonth
                    Button {
                        Task { await viewModel.selectMonth(month) }
                    } label: {
                        Text(DomainDisplayFormatter.ledgerMonthLabel(month))
                            .font(.caption.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? MiraSurface.card : MiraSurface.elevated)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        isSelected ? tint.opacity(0.65) : MiraSurface.hairline,
                                        lineWidth: isSelected ? 1.25 : 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func overviewCard(summary: LedgerMonthSummary, tint: Color) -> some View {
        let primaryName = DomainDisplayFormatter.ledgerCurrencyName(.primary, game: summary.game)
        let secondaryName = DomainDisplayFormatter.ledgerCurrencyName(.secondary, game: summary.game)

        return SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                HStack(alignment: .center, spacing: MiraSpacing.xSmall) {
                    Text(.ledgerMonthlyTotalCurrency(primaryName))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let badge = summary.monthOverMonthBadge {
                        StatusBadge(
                            DomainDisplayFormatter.ledgerMonthOverMonth(badge),
                            tone: badge.isPositive ? .success : .neutral
                        )
                    }
                }
                // 固定行高，确保有无环比徽标切换月份时卡片高度一致、不发生上下跳动。
                .frame(minHeight: 24)

                HStack(alignment: .firstTextBaseline, spacing: MiraSpacing.xSmall) {
                    Text(verbatim: "\(summary.primaryAmount.formatted())")
                        .font(.system(.largeTitle, design: .default).weight(.bold))
                        .foregroundStyle(tint)
                        .miraMonospacedMetric()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    StatusBadge(String(localized: .ledgerEstimatedPulls(summary.estimatedPulls)), tone: .accent)
                    Spacer(minLength: 0)
                }

                Divider().overlay(MiraSurface.hairline)

                HStack(alignment: .top, spacing: MiraSpacing.small) {
                    overviewStatColumn(
                        label: String(localized: .ledgerMonthlyCurrency(secondaryName)),
                        value: summary.secondaryAmount.formatted(),
                        valueColor: .primary
                    )
                    if let todayPrimary = summary.todayPrimaryAmount {
                        overviewStatColumn(
                            label: String(localized: .ledgerTodayCurrency(primaryName)),
                            value: "+\(todayPrimary.formatted())",
                            valueColor: MiraSemanticColor.success
                        )
                    }
                    if let lastPrimary = summary.lastMonthPrimaryAmount {
                        overviewStatColumn(
                            label: String(localized: .ledgerLastMonthCurrency(primaryName)),
                            value: lastPrimary.formatted(),
                            valueColor: .secondary
                        )
                    }
                }
            }
        }
    }

    private func overviewStatColumn(label: String, value: String, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
                .miraMonospacedMetric()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func breakdownCard(categories: [LedgerCategoryShare], tint: Color) -> some View {
        let primaryName = DomainDisplayFormatter.ledgerCurrencyName(.primary, game: viewModel.selectedGame)
        let maxAmount = max(1, categories.map(\.amount).max() ?? 1)

        return SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                HStack {
                    Text(.ledgerBreakdownTitle(primaryName))
                        .font(.headline)
                    Spacer()
                    Text(.ledgerBreakdownCount(categories.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .miraMonospacedMetric()
                }

                VStack(spacing: MiraSpacing.small) {
                    ForEach(categories) { item in
                        let ratio = min(1.0, max(0.03, CGFloat(max(0, item.amount)) / CGFloat(maxAmount)))
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline, spacing: MiraSpacing.xSmall) {
                                Text(LedgerCategoryFormatter.displayName(for: item.actionName))
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text(item.amount.formatted())
                                    .font(.subheadline.weight(.semibold))
                                    .miraMonospacedMetric()
                                Text(verbatim: "\(item.percent)%")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .miraMonospacedMetric()
                                    .frame(minWidth: 36, alignment: .trailing)
                            }

                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule(style: .continuous)
                                        .fill(MiraSurface.elevated)
                                    Capsule(style: .continuous)
                                        .fill(tint.opacity(0.82))
                                        .frame(width: proxy.size.width * ratio)
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
            }
        }
    }

    private func detailListCard(tint: Color) -> some View {
        let currencyBinding = Binding<LedgerCurrencyType>(
            get: { viewModel.selectedCurrencyType },
            set: { nextType in
                Task { await viewModel.selectCurrencyType(nextType) }
            }
        )

        return SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                HStack {
                    Text(.ledgerTransactionsTitle)
                        .font(.headline)
                    Spacer()
                }

                Picker(.ledgerTransactionsCurrencyPicker, selection: currencyBinding) {
                    ForEach(LedgerCurrencyType.allCases) { type in
                        Text(DomainDisplayFormatter.ledgerCurrencyName(type, game: viewModel.selectedGame)).tag(type)
                    }
                }
                .pickerStyle(.segmented)

                if viewModel.isLoadingDetails && viewModel.detailEntries.isEmpty {
                    HStack(spacing: MiraSpacing.xSmall) {
                        ProgressView()
                            .controlSize(.small)
                        Text(.ledgerTransactionsLoading)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, MiraSpacing.small)
                } else if viewModel.detailEntries.isEmpty {
                    Text(.ledgerTransactionsEmpty)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, MiraSpacing.small)
                } else {
                    ForEach(Array(viewModel.detailEntries.enumerated()), id: \.element.id) { index, entry in
                        HStack(spacing: MiraSpacing.xSmall) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(
                                    LedgerCategoryFormatter.displayName(
                                        for: entry.actionName, fallback: .ledgerCategoryTransaction)
                                )
                                .font(.subheadline)
                                .lineLimit(1)
                                if !entry.time.isEmpty {
                                    Text(entry.time)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .miraMonospacedMetric()
                                }
                            }
                            Spacer()
                            Text(
                                verbatim: entry.amount >= 0
                                    ? "+\(entry.amount.formatted())" : "\(entry.amount.formatted())"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(entry.amount >= 0 ? tint : MiraSemanticColor.warning)
                            .miraMonospacedMetric()
                        }
                        .padding(.vertical, 4)

                        if index + 1 < viewModel.detailEntries.count {
                            Divider().overlay(MiraSurface.hairline)
                        }
                    }

                    if viewModel.hasMoreDetails {
                        Button {
                            Task { await viewModel.loadDetails(reset: false) }
                        } label: {
                            HStack {
                                Spacer()
                                if viewModel.isLoadingDetails {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Text(.ledgerTransactionsLoadMore)
                                        .font(.subheadline.weight(.medium))
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(viewModel.isLoadingDetails)
                        .padding(.top, 4)
                    }
                }
            }
        }
    }
}
