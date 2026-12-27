import Foundation
import MiraUI
import SwiftUI

struct GachaPityCardView: View {
    let current: Int
    let hardPity: Int
    let softPity: Int
    let guaranteed: Bool?
    let tint: Color

    var body: some View {
        let remaining = max(0, hardPity - current)

        SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(verbatim: "\(current)")
                                .font(.system(.largeTitle, design: .default).weight(.bold))
                                .foregroundStyle(current >= softPity ? GachaPullPalette.tier4 : .primary)
                            Text("/ " + String(localized: .gachaPullsCount(hardPity)))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        .miraMonospacedMetric()

                        Text(.gachaPityRemaining(remaining))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    }

                    Spacer(minLength: 8)

                    if let guaranteed {
                        StatusBadge(
                            guaranteed ? String(localized: .gachaPityGuaranteed) : String(localized: .gachaPityFifty),
                            tone: guaranteed ? .success : .neutral
                        )
                    }
                }

                GachaPityBarView(current: current, hardPity: hardPity, softPityStart: softPity, tint: tint)
            }
        }
    }
}
