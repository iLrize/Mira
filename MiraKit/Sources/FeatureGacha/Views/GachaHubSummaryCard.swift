import Foundation
import MiraDomain
import MiraUI
import SwiftUI

public struct GachaHubSummaryCard: View {
    let game: GameID
    let digest: GachaHubDigest?

    public init(game: GameID, digest: GachaHubDigest?) {
        self.game = game
        self.digest = digest
    }

    public var body: some View {
        let accent = MiraSemanticColor.gameAccent(for: game)

        SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                HStack(spacing: MiraSpacing.xSmall) {
                    Image(systemName: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                    Text(sectionTitle)
                        .font(.headline)
                    Spacer()
                    if let digest, digest.totalPulls > 0 {
                        Text(.gachaSummaryTotal(digest.totalPulls))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }

                if let digest, digest.totalPulls > 0 {
                    VStack(spacing: MiraSpacing.xSmall) {
                        ForEach(digest.featuredPools) { pool in
                            poolProgressRow(pool: pool, tint: accent)
                        }
                    }

                    if let latestName = digest.latestTopItemName, let latestCost = digest.latestTopItemCost {
                        Divider().overlay(MiraSurface.hairline)
                        HStack {
                            Text(.gachaSummaryLatest(digest.topLabel, latestName))
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text(.gachaPullsCount(latestCost))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(accent)
                                .miraMonospacedMetric()
                            if let date = digest.latestTopItemDate {
                                Text(verbatim: "· \(date)")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .miraMonospacedMetric()
                            }
                        }
                    }
                } else {
                    Text(.gachaSummaryEmpty)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var sectionTitle: String {
        switch game {
        case .genshin: String(localized: .gachaSectionGenshin)
        case .starRail: String(localized: .gachaSectionStarrail)
        case .zzz: String(localized: .gachaSectionZzz)
        default: String(localized: .gachaSectionDefault)
        }
    }

    private func poolProgressRow(pool: GachaPoolStripItem, tint: Color) -> some View {
        let inSoft = pool.currentPity >= pool.softPityStart
        let ratio = min(1.0, max(0.0, CGFloat(pool.currentPity) / CGFloat(max(1, pool.hardPity))))

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(pool.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if pool.isGuaranteed == true {
                    StatusBadge(String(localized: .gachaPityGuaranteed), tone: .success)
                }
                Spacer()
                Text(verbatim: "\(pool.currentPity) / \(pool.hardPity)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(inSoft ? MiraSemanticColor.warning : .primary)
                    .miraMonospacedMetric()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(MiraSurface.elevated)
                    Capsule(style: .continuous)
                        .fill(inSoft ? MiraSemanticColor.warning : tint)
                        .frame(width: max(proxy.size.width * ratio, pool.currentPity > 0 ? 5 : 0))
                }
            }
            .frame(height: 5)
        }
    }
}
