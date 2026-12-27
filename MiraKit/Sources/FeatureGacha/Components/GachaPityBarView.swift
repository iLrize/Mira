import MiraUI
import SwiftUI

/// 保底进度标尺，按 `softPityStart / hardPity` 比例定位软保底刻度。
struct GachaPityBarView: View {
    let current: Int
    let hardPity: Int
    let softPityStart: Int
    let tint: Color

    var body: some View {
        let safeHard = max(1, hardPity)
        let softRatio = min(1.0, max(0.0, CGFloat(softPityStart) / CGFloat(safeHard)))
        let progress = min(1.0, max(0.0, CGFloat(current) / CGFloat(safeHard)))

        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let softOffset = softRatio * width

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(MiraSurface.elevated)

                    if softOffset < width {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 0,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 5,
                            topTrailingRadius: 5,
                            style: .continuous
                        )
                        .fill(GachaPullPalette.tier4.opacity(0.14))
                        .frame(width: max(0, width - softOffset))
                        .offset(x: softOffset)
                    }

                    Capsule(style: .continuous)
                        .fill(current >= softPityStart ? GachaPullPalette.tier4 : tint)
                        .frame(width: max(progress * width, current > 0 ? 6 : 0))

                    Rectangle()
                        .fill(Color.primary.opacity(0.35))
                        .frame(width: 1.5, height: 14)
                        .offset(x: max(0, min(width - 1.5, softOffset)))
                }
            }
            .frame(height: 10)

            GeometryReader { proxy in
                let width = proxy.size.width
                let clampedSoftX = max(24, min(width - 28, softRatio * width))
                ZStack(alignment: .leading) {
                    Text(verbatim: "0")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: "\(softPityStart)")
                        .foregroundStyle(current >= softPityStart ? GachaPullPalette.tier4 : .secondary)
                        .position(x: clampedSoftX, y: 7)
                    Text(verbatim: "\(safeHard)")
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(height: 14)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .miraMonospacedMetric()
        }
    }
}
