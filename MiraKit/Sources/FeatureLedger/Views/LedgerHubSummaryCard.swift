import Foundation
import MiraDomain
import MiraUI
import SwiftUI

public struct LedgerHubSummaryCard: View {
    let game: GameID
    let availability: FeatureAvailability<LedgerAvailabilityReason>
    let summary: LedgerMonthSummary?
    let isLoading: Bool
    let errorPresentation: ErrorPresentation?
    let onRetry: () -> Void

    public init(
        game: GameID,
        availability: FeatureAvailability<LedgerAvailabilityReason>,
        summary: LedgerMonthSummary?,
        isLoading: Bool,
        errorPresentation: ErrorPresentation?,
        onRetry: @escaping () -> Void
    ) {
        self.game = game
        self.availability = availability
        self.summary = summary
        self.isLoading = isLoading
        self.errorPresentation = errorPresentation
        self.onRetry = onRetry
    }

    public var body: some View {
        let accent = MiraSemanticColor.gameAccent(for: game)

        SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                HStack(spacing: MiraSpacing.xSmall) {
                    Image(systemName: "chart.bar.doc.horizontal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                    Text(DomainDisplayFormatter.ledgerSectionTitle(for: game))
                        .font(.headline)
                    Spacer()
                    if let summary {
                        Text(DomainDisplayFormatter.ledgerMonthLabel(summary.currentMonth))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if case .available = availability {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }

                switch availability {
                case .available:
                    if let summary {
                        HStack(alignment: .firstTextBaseline, spacing: MiraSpacing.xSmall) {
                            Text(verbatim: "\(summary.primaryAmount.formatted())")
                                .font(.title2.weight(.bold))
                                .foregroundStyle(accent)
                                .miraMonospacedMetric()
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(DomainDisplayFormatter.ledgerCurrencyName(.primary, game: game))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            StatusBadge(String(localized: .ledgerEstimatedPulls(summary.estimatedPulls)), tone: .accent)
                            Spacer(minLength: 4)
                            if let badge = summary.monthOverMonthBadge {
                                StatusBadge(
                                    DomainDisplayFormatter.ledgerMonthOverMonth(badge),
                                    tone: badge.isPositive ? .success : .neutral
                                )
                            }
                        }
                        .frame(minHeight: 30)

                        HStack(spacing: MiraSpacing.medium) {
                            Text(
                                verbatim:
                                    "\(DomainDisplayFormatter.ledgerCurrencyName(.secondary, game: game)) \(summary.secondaryAmount.formatted())"
                            )
                            if let today = summary.todayPrimaryAmount {
                                Text(.ledgerTodayDelta(today.formatted()))
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .miraMonospacedMetric()
                    } else if isLoading {
                        HStack(spacing: MiraSpacing.xSmall) {
                            ProgressView()
                                .controlSize(.small)
                            Text(.ledgerHubLoading)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } else if let errorPresentation {
                        HStack {
                            Text(errorPresentation.title)
                                .font(.footnote)
                                .foregroundStyle(MiraSemanticColor.error)
                            Spacer()
                            Button(.commonRetry, action: onRetry)
                                .font(.caption.weight(.medium))
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                        }
                    } else {
                        Text(.ledgerHubPrompt)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                case .degraded(let reason, _), .unavailable(let reason, _):
                    Text(reason.localizedMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
