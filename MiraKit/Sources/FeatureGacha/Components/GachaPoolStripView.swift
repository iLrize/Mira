import MiraUI
import SwiftUI

struct GachaPoolStripView: View {
    let items: [GachaPoolStripItem]
    let selectedID: String
    let tint: Color
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MiraSpacing.xSmall) {
                ForEach(items) { item in
                    let isSelected = item.id == selectedID
                    let isEmptySecondary = !item.isPrimary && item.totalPulls == 0
                    let inSoftPity = item.currentPity >= item.softPityStart

                    Button {
                        onSelect(item.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Text(item.title)
                                    .font(.caption.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? .primary : .secondary)
                                if item.isGuaranteed == true {
                                    Circle()
                                        .fill(MiraSemanticColor.success)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            HStack(spacing: 3) {
                                Text(verbatim: "\(item.currentPity)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(
                                        inSoftPity ? GachaPullPalette.tier4 : (isSelected ? tint : .primary)
                                    )
                                Text(verbatim: "/ \(item.hardPity)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .miraMonospacedMetric()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(
                                    isSelected
                                        ? MiraSurface.card
                                        : MiraSurface.elevated.opacity(isEmptySecondary ? 0.45 : 0.75)
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(
                                    isSelected ? tint.opacity(0.65) : MiraSurface.hairline,
                                    lineWidth: isSelected ? 1.25 : 1
                                )
                        )
                        .opacity(isEmptySecondary && !isSelected ? 0.65 : 1.0)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }
}
