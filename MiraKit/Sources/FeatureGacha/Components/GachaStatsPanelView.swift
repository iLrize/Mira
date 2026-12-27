import Foundation
import MiraUI
import SwiftUI

/// 卡池统计面板：UP 池 2×2 四格，非 UP 池收折为 1×2 两格。
struct GachaStatsPanelView: View {
    let tracksGuarantee: Bool
    let avgCost: Double?
    let avgUPCost: Double?
    let upWinRate: Double?
    let totalPulls: Int
    let topCount: Int
    let topLabel: String
    let minCost: Int?
    let maxCost: Int?

    var body: some View {
        let topRateText: String? =
            if totalPulls > 0 {
                String(format: "%.2f%%", Double(topCount) / Double(totalPulls) * 100)
            } else {
                nil
            }
        let rangeFootnote: String? =
            if let minCost, let maxCost {
                String(localized: .gachaStatsMinMax(minCost, maxCost))
            } else {
                nil
            }
        let totalFootnote: String =
            if let topRateText {
                "\(topLabel) \(topCount) · \(topRateText)"
            } else {
                "\(topLabel) \(topCount)"
            }

        SurfaceCard(padding: 0) {
            if tracksGuarantee {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        metricCell(
                            label: String(localized: .gachaStatsAvgTop),
                            value: avgCost.map { String(localized: .gachaPullsDecimal(String(format: "%.1f", $0))) }
                                ?? "—",
                            footnote: rangeFootnote
                        )
                        Divider().overlay(MiraSurface.hairline)
                        metricCell(
                            label: String(localized: .gachaStatsAvgFeatured),
                            value: avgUPCost.map { String(localized: .gachaPullsDecimal(String(format: "%.1f", $0))) }
                                ?? "—",
                            footnote: avgUPCost == nil
                                ? String(localized: .gachaStatsNoFeatured) : String(localized: .gachaStatsIncludingLost)
                        )
                    }

                    Divider().overlay(MiraSurface.hairline)

                    HStack(spacing: 0) {
                        metricCell(
                            label: String(localized: .gachaStatsWinRate),
                            value: upWinRate.map { String(format: "%.1f%%", $0 * 100) } ?? "—",
                            footnote: upWinRate == nil
                                ? String(localized: .gachaStatsNoFifty) : String(localized: .gachaStatsFiftySubtitle)
                        )
                        Divider().overlay(MiraSurface.hairline)
                        metricCell(
                            label: String(localized: .gachaStatsTotalPulls),
                            value: String(localized: .gachaPullsCount(totalPulls)),
                            footnote: totalFootnote
                        )
                    }
                }
            } else {
                HStack(spacing: 0) {
                    metricCell(
                        label: String(localized: .gachaStatsAvgTop),
                        value: avgCost.map { String(localized: .gachaPullsDecimal(String(format: "%.1f", $0))) } ?? "—",
                        footnote: rangeFootnote
                    )
                    Divider().overlay(MiraSurface.hairline)
                    metricCell(
                        label: String(localized: .gachaStatsTotalPulls),
                        value: String(localized: .gachaPullsCount(totalPulls)),
                        footnote: totalFootnote
                    )
                }
            }
        }
    }

    private func metricCell(label: String, value: String, footnote: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.title3.weight(.semibold))
                .miraMonospacedMetric()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let footnote {
                Text(footnote)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .miraMonospacedMetric()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MiraSpacing.medium)
        .padding(.vertical, MiraSpacing.small)
    }
}

struct GachaEmptyCardView: View {
    let onSync: () -> Void
    let onImport: () -> Void

    var body: some View {
        SurfaceCard {
            VStack(spacing: MiraSpacing.small) {
                Text(.gachaPoolEmpty)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: MiraSpacing.small) {
                    Button(.gachaActionSync, action: onSync)
                        .buttonStyle(.borderedProminent)
                    Button(.gachaActionImport, action: onImport)
                        .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, MiraSpacing.medium)
        }
    }
}
