import MiraUI
import SwiftUI

struct GachaPullTimelineRow: View {
    let ordinal: Int?
    let name: String
    let dateText: String
    let pullCost: Int
    let hardPity: Int
    let softPityStart: Int
    let isStandard: Bool
    let isExpanded: Bool
    let tint: Color

    private var barColor: Color {
        GachaPullPalette.color(for: pullCost, hardPity: max(1, hardPity), softPityStart: softPityStart)
    }

    var body: some View {
        let safeHard = max(1, hardPity)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: MiraSpacing.xSmall) {
                if let ordinal {
                    Text(verbatim: "#\(ordinal)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.tertiary)
                        .miraMonospacedMetric()
                        .frame(minWidth: 24, alignment: .leading)
                }
                Text(name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                if isStandard {
                    StatusBadge(String(localized: .gachaBadgeStandard), tone: .warning)
                }
                Spacer(minLength: 4)
                Text(dateText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .miraMonospacedMetric()
                Text(.gachaPullsCount(pullCost))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(barColor)
                    .miraMonospacedMetric()
                    .frame(minWidth: 46, alignment: .trailing)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }

            GeometryReader { proxy in
                let ratio = min(1.0, max(0.05, CGFloat(pullCost) / CGFloat(safeHard)))
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(MiraSurface.elevated)
                    Capsule(style: .continuous)
                        .fill(barColor.opacity(0.88))
                        .frame(width: proxy.size.width * ratio)
                }
            }
            .frame(height: 6)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}
