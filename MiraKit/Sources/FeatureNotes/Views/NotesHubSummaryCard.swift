import Foundation
import MiraDomain
import MiraUI
import SwiftUI

public struct NotesHubSummaryCard: View {
    let game: GameID
    let snapshot: GameNoteSnapshot?
    let hasBoundRole: Bool
    let isLoading: Bool
    let errorPresentation: ErrorPresentation?
    let onRetry: () -> Void

    public init(
        game: GameID,
        snapshot: GameNoteSnapshot?,
        hasBoundRole: Bool,
        isLoading: Bool,
        errorPresentation: ErrorPresentation?,
        onRetry: @escaping () -> Void
    ) {
        self.game = game
        self.snapshot = snapshot
        self.hasBoundRole = hasBoundRole
        self.isLoading = isLoading
        self.errorPresentation = errorPresentation
        self.onRetry = onRetry
    }

    public var body: some View {
        let accent = MiraSemanticColor.gameAccent(for: game)

        SurfaceCard {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let now = context.date
                VStack(alignment: .leading, spacing: MiraSpacing.small) {
                    HStack(spacing: MiraSpacing.xSmall) {
                        Image(systemName: "bolt.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent)
                        Text(.notesTitle)
                            .font(.headline)
                        Spacer()
                        if isLoading {
                            ProgressView()
                                .controlSize(.small)
                        } else if let snapshot {
                            StatusBadge(
                                DomainDisplayFormatter.noteFullClock(for: snapshot, at: now),
                                tone: snapshot.isFull(at: now) ? .warning : .neutral
                            )
                        }
                        if hasBoundRole {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }

                    if !hasBoundRole {
                        Text(.notesHubEmptyRole)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else if let snapshot {
                        let current = snapshot.projectedPrimaryValue(at: now)
                        let ratio = snapshot.progressRatio(at: now)
                        let isFull = snapshot.isFull(at: now)

                        HStack(alignment: .firstTextBaseline) {
                            Text(DomainDisplayFormatter.notePrimaryResourceName(for: snapshot.game))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(verbatim: "\(current)")
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(.primary)
                                    .miraMonospacedMetric()
                                Text(verbatim: "/ \(snapshot.maxPrimaryValue)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .miraMonospacedMetric()
                            }
                        }

                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(MiraSurface.elevated)
                                Capsule(style: .continuous)
                                    .fill(isFull ? MiraSemanticColor.warning : accent)
                                    .frame(width: max(ratio > 0 ? 6 : 0, proxy.size.width * ratio))
                            }
                        }
                        .frame(height: 5.5)

                        HStack(spacing: MiraSpacing.medium) {
                            ForEach(quickMetrics(for: snapshot), id: \.label) { item in
                                HStack(spacing: 4) {
                                    Text(item.label)
                                        .foregroundStyle(.secondary)
                                    Text(item.value)
                                        .fontWeight(.medium)
                                        .miraMonospacedMetric()
                                }
                                .font(.caption)
                            }
                            Spacer(minLength: 0)
                        }
                    } else if let errorPresentation {
                        HStack {
                            Text(errorPresentation.message)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Spacer()
                            Button(.commonRetry, action: onRetry)
                                .font(.caption.weight(.medium))
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                        }
                    } else {
                        Text(.notesHubPullPrompt)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func quickMetrics(for snapshot: GameNoteSnapshot) -> [(label: String, value: String)] {
        switch snapshot {
        case .genshin(let g):
            return [
                (String(localized: .notesGenshinCommissions), "\(g.finishedTaskNum)/\(g.totalTaskNum)"),
                (String(localized: .notesGenshinRealmCurrency), "\(g.currentHomeCoin)/\(g.maxHomeCoin)"),
                (String(localized: .notesCompactExpeditions), "\(g.currentExpeditionNum)/\(g.maxExpeditionNum)"),
            ]
        case .starRail(let sr):
            var items: [(String, String)] = [
                (String(localized: .notesStarrailTraining), "\(sr.currentTrainScore)/\(sr.maxTrainScore)"),
                (String(localized: .notesCompactExpeditions), "\(sr.acceptedExpeditionNum)/\(sr.totalExpeditionNum)"),
            ]
            if sr.currentReserveStamina > 0 {
                items.insert((String(localized: .notesCompactReserve), "+\(sr.currentReserveStamina)"), at: 0)
            }
            return items
        case .zzz(let z):
            return [
                (String(localized: .notesCompactEngagement), "\(z.currentVitality)/\(z.maxVitality)"),
                (
                    String(localized: .notesCompactVideoStore),
                    z.isVHSSaleDone
                        ? String(localized: .notesCompactVideoOpen) : String(localized: .notesZzzVideoClosed)
                ),
                (
                    String(localized: .notesCompactScratchCard),
                    z.isCardSignDone ? String(localized: .notesStatusDone) : String(localized: .notesStatusPending)
                ),
            ]
        }
    }
}
