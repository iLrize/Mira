import Foundation
import MiraUI
import SwiftUI

nonisolated struct GachaChartPoint: Identifiable, Equatable, Sendable {
    let id: String
    let order: Int
    let name: String
    let pullCost: Int
    let isStandard: Bool

    var orderLabel: String {
        "#\(order)"
    }
}

/// 出金抽数柱状图：统一坐标函数对齐柱高、软保底/均值虚线与右侧刻度。
struct GachaPullDistributionChartCard: View, Equatable {
    let entries: [GachaChartPoint]
    let hardPity: Int
    let softPityStart: Int
    let avgCost: Double?

    @State private var isExpanded = true

    nonisolated static func == (lhs: GachaPullDistributionChartCard, rhs: GachaPullDistributionChartCard) -> Bool {
        lhs.entries == rhs.entries
            && lhs.hardPity == rhs.hardPity
            && lhs.softPityStart == rhs.softPityStart
            && lhs.avgCost == rhs.avgCost
    }

    private let topLabelHeight: CGFloat = 14
    private let labelGap: CGFloat = 3
    private let plotHeight: CGFloat = 112
    private let bottomLabelHeight: CGFloat = 14
    private let barWidth: CGFloat = 18
    private let barSpacing: CGFloat = 7

    private var topInset: CGFloat { topLabelHeight + labelGap }
    private var bottomInset: CGFloat { bottomLabelHeight + labelGap }
    private var totalChartHeight: CGFloat { topInset + plotHeight + bottomInset }

    var body: some View {
        if entries.count >= 2 {
            let safeHard = max(1, hardPity)

            SurfaceCard {
                DisclosureGroup(isExpanded: $isExpanded) {
                    HStack(alignment: .top, spacing: 6) {
                        ZStack(alignment: .topLeading) {
                            referenceOverlay(safeHard: safeHard)

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .bottom, spacing: barSpacing) {
                                    ForEach(entries) { point in
                                        barColumn(point: point, safeHard: safeHard)
                                    }
                                }
                                .padding(.horizontal, 4)
                            }
                            .defaultScrollAnchor(.trailing)
                        }
                        .frame(height: totalChartHeight)

                        rightAxisLabels(safeHard: safeHard)
                            .frame(width: 24, height: totalChartHeight)
                    }
                    .padding(.top, MiraSpacing.xSmall)
                } label: {
                    HStack {
                        Text(.gachaChartTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(.gachaChartTotalCount(entries.count))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    }
                }
                .tint(.secondary)
            }
        }
    }

    private func yPosition(for value: Double, safeHard: Int) -> CGFloat {
        let clamped = min(Double(safeHard), max(0.0, value))
        let ratio = CGFloat(clamped / Double(safeHard))
        return topInset + (1.0 - ratio) * plotHeight
    }

    private func referenceOverlay(safeHard: Int) -> some View {
        let hardY = yPosition(for: Double(safeHard), safeHard: safeHard)
        let softY = yPosition(for: Double(softPityStart), safeHard: safeHard)
        let baseY = yPosition(for: 0, safeHard: safeHard)
        let avgY = avgCost.map { yPosition(for: $0, safeHard: safeHard) }

        return Canvas { context, size in
            func drawHorizontalLine(y: CGFloat, color: Color, dash: [CGFloat]) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: dash.isEmpty ? 0.8 : 1, dash: dash)
                )
            }

            drawHorizontalLine(y: hardY, color: MiraSurface.hairline, dash: [])
            drawHorizontalLine(y: baseY, color: MiraSurface.hairline, dash: [])
            drawHorizontalLine(y: softY, color: GachaPullPalette.tier4.opacity(0.6), dash: [4, 3])
            if let avgY {
                drawHorizontalLine(y: avgY, color: Color.secondary.opacity(0.45), dash: [2, 2])
            }
        }
        .allowsHitTesting(false)
    }

    private func rightAxisLabels(safeHard: Int) -> some View {
        let hardY = yPosition(for: Double(safeHard), safeHard: safeHard)
        let softY = yPosition(for: Double(softPityStart), safeHard: safeHard)
        let baseY = yPosition(for: 0, safeHard: safeHard)

        return ZStack {
            Text(verbatim: "\(safeHard)")
                .position(x: 12, y: hardY)
            Text(verbatim: "\(softPityStart)")
                .foregroundStyle(GachaPullPalette.tier4)
                .position(x: 12, y: softY)
            Text(verbatim: "0")
                .position(x: 12, y: baseY)
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .miraMonospacedMetric()
    }

    private func barColumn(point: GachaChartPoint, safeHard: Int) -> some View {
        let ratio = min(1.0, max(0.03, CGFloat(point.pullCost) / CGFloat(safeHard)))
        let barHeight = max(4, ratio * plotHeight)
        let color = GachaPullPalette.color(
            for: point.pullCost,
            hardPity: safeHard,
            softPityStart: softPityStart
        )

        return VStack(spacing: labelGap) {
            Spacer(minLength: 0)

            Text(verbatim: "\(point.pullCost)")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(height: topLabelHeight)

            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(color)
                .frame(width: barWidth, height: barHeight)

            Text(point.orderLabel)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(height: bottomLabelHeight)
        }
        .frame(width: barWidth + 4, height: totalChartHeight, alignment: .bottom)
        .miraMonospacedMetric()
    }
}
