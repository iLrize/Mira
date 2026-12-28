import Foundation
import MiraDomain
import MiraUI
import SwiftUI

public struct NotesDetailView: View {
    @Bindable var viewModel: NotesWorkspaceViewModel

    public init(viewModel: NotesWorkspaceViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let accent = MiraSemanticColor.gameAccent(for: viewModel.selectedGame)

        ScrollView {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let now = context.date
                LazyVStack(spacing: MiraSpacing.medium) {
                    if let snapshot = viewModel.activeSnapshot {
                        primaryStaminaCard(snapshot: snapshot, accent: accent, now: now)
                        detailMetricsSection(snapshot: snapshot, accent: accent)
                        metadataFooter(snapshot: snapshot)
                    } else if viewModel.isLoadingActive {
                        SurfaceCard {
                            HStack(spacing: MiraSpacing.small) {
                                ProgressView()
                                Text(.notesLoading)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, MiraSpacing.medium)
                        }
                    } else if let error = viewModel.activeError {
                        SurfaceCard {
                            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                                Text(error.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MiraSemanticColor.error)
                                Text(error.message)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                Button(.notesRefetch) {
                                    Task { await viewModel.refreshActive() }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    } else {
                        SurfaceCard {
                            Text(.notesEmptyRole)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, MiraSpacing.medium)
                        }
                    }
                }
                .padding(MiraSpacing.medium)
            }
        }
        .background(MiraSurface.canvas)
        .navigationTitle(.notesTitle)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await viewModel.refreshActive() }
                } label: {
                    if viewModel.isLoadingActive {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(viewModel.isLoadingActive || viewModel.activeRole == nil)
            }
        }
        .refreshable {
            await viewModel.refreshActive()
        }
    }

    private func primaryStaminaCard(snapshot: GameNoteSnapshot, accent: Color, now: Date) -> some View {
        let current = snapshot.projectedPrimaryValue(at: now)
        let ratio = snapshot.progressRatio(at: now)
        let isFull = snapshot.isFull(at: now)

        return SurfaceCard {
            VStack(alignment: .leading, spacing: MiraSpacing.small) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DomainDisplayFormatter.notePrimaryResourceName(for: snapshot.game))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(snapshot.roleNickname.isEmpty ? snapshot.roleUID : snapshot.roleNickname)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    StatusBadge(
                        DomainDisplayFormatter.noteFullClock(for: snapshot, at: now),
                        tone: isFull ? .warning : .neutral
                    )
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: "\(current)")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .miraMonospacedMetric()
                    Text(verbatim: "/ \(snapshot.maxPrimaryValue)")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                        .miraMonospacedMetric()
                    Spacer()
                    if case .starRail(let sr) = snapshot, sr.currentReserveStamina > 0 {
                        StatusBadge(String(localized: .notesReservePlus(sr.currentReserveStamina)), tone: .neutral)
                    }
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(MiraSurface.elevated)
                        Capsule(style: .continuous)
                            .fill(isFull ? MiraSemanticColor.warning : accent)
                            .frame(width: max(ratio > 0 ? 8 : 0, proxy.size.width * ratio))
                    }
                }
                .frame(height: 7)

                HStack {
                    Text(
                        isFull
                            ? String(localized: .notesRecoveryCapped)
                            : String(
                                localized: .notesRecoveryRemaining(
                                    DomainDisplayFormatter.noteRemainingShort(for: snapshot, at: now)))
                    )
                    .font(.caption)
                    .foregroundStyle(isFull ? MiraSemanticColor.warning : .secondary)
                    .miraMonospacedMetric()
                    Spacer()
                    Text(verbatim: "UID \(snapshot.roleUID)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .miraMonospacedMetric()
                }
            }
        }
    }

    @ViewBuilder
    private func detailMetricsSection(snapshot: GameNoteSnapshot, accent: Color) -> some View {
        switch snapshot {
        case .genshin(let g): genshinMetricsCard(g)
        case .starRail(let sr): starRailMetricsCard(sr)
        case .zzz(let z): zzzMetricsCard(z)
        }
    }

    private func genshinMetricsCard(_ g: GenshinNoteSnapshot) -> some View {
        SurfaceCard(padding: 0) {
            VStack(spacing: 0) {
                metricRow(
                    title: String(localized: .notesGenshinCommissions),
                    value: "\(g.finishedTaskNum) / \(g.totalTaskNum)",
                    subtitle: g.isExtraTaskRewardReceived
                        ? String(localized: .notesGenshinBonusClaimed) : String(localized: .notesGenshinBonusUnclaimed),
                    isDone: g.finishedTaskNum >= g.totalTaskNum && g.isExtraTaskRewardReceived
                )
                Divider().overlay(MiraSurface.hairline)
                metricRow(
                    title: String(localized: .notesGenshinRealmCurrency),
                    value: "\(g.currentHomeCoin) / \(g.maxHomeCoin)",
                    subtitle: g.currentHomeCoin >= g.maxHomeCoin ? String(localized: .notesGenshinRealmFull) : nil,
                    isDone: false
                )
                Divider().overlay(MiraSurface.hairline)
                metricRow(
                    title: String(localized: .notesGenshinExpeditions),
                    value: "\(g.currentExpeditionNum) / \(g.maxExpeditionNum)",
                    subtitle: nil,
                    isDone: g.currentExpeditionNum >= g.maxExpeditionNum
                )
                if let cur = g.weekActiveCurrent, let total = g.weekActiveTotal, total > 0 {
                    Divider().overlay(MiraSurface.hairline)
                    metricRow(
                        title: String(localized: .notesWeeklyProgress),
                        value: "\(cur) / \(total)",
                        subtitle: nil,
                        isDone: cur >= total
                    )
                }
            }
        }
    }

    private func starRailMetricsCard(_ sr: StarRailNoteSnapshot) -> some View {
        SurfaceCard(padding: 0) {
            VStack(spacing: 0) {
                metricRow(
                    title: String(localized: .notesStarrailTraining),
                    value: "\(sr.currentTrainScore) / \(sr.maxTrainScore)",
                    subtitle: nil,
                    isDone: sr.currentTrainScore >= sr.maxTrainScore
                )
                Divider().overlay(MiraSurface.hairline)
                metricRow(
                    title: String(localized: .notesStarrailSimUniverse),
                    value: "\(sr.currentRogueScore) / \(sr.maxRogueScore)",
                    subtitle: nil,
                    isDone: sr.currentRogueScore >= sr.maxRogueScore
                )
                if let cur = sr.rogueTournWeeklyCurrent, let maxVal = sr.rogueTournWeeklyMax, maxVal > 0 {
                    Divider().overlay(MiraSurface.hairline)
                    metricRow(
                        title: String(localized: .notesStarrailDivUniverse),
                        value: "\(cur) / \(maxVal)",
                        subtitle: nil,
                        isDone: cur >= maxVal
                    )
                }
                Divider().overlay(MiraSurface.hairline)
                metricRow(
                    title: String(localized: .notesStarrailAssignments),
                    value: "\(sr.acceptedExpeditionNum) / \(sr.totalExpeditionNum)",
                    subtitle: nil,
                    isDone: sr.acceptedExpeditionNum >= sr.totalExpeditionNum
                )
                if sr.currentReserveStamina > 0 {
                    Divider().overlay(MiraSurface.hairline)
                    metricRow(
                        title: String(localized: .notesStarrailReserve),
                        value: "\(sr.currentReserveStamina)",
                        subtitle: sr.isReserveStaminaFull ? String(localized: .notesStarrailReserveFull) : nil,
                        isDone: false
                    )
                }
            }
        }
    }

    private func zzzMetricsCard(_ z: ZZZNoteSnapshot) -> some View {
        SurfaceCard(padding: 0) {
            VStack(spacing: 0) {
                metricRow(
                    title: String(localized: .notesZzzEngagement),
                    value: "\(z.currentVitality) / \(z.maxVitality)",
                    subtitle: nil,
                    isDone: z.currentVitality >= z.maxVitality
                )
                Divider().overlay(MiraSurface.hairline)
                metricRow(
                    title: String(localized: .notesZzzVideoStore),
                    value: z.isVHSSaleDone
                        ? String(localized: .notesZzzVideoOpen) : String(localized: .notesZzzVideoClosed),
                    subtitle: nil,
                    isDone: z.isVHSSaleDone
                )
                Divider().overlay(MiraSurface.hairline)
                metricRow(
                    title: String(localized: .notesZzzScratchCard),
                    value: z.isCardSignDone
                        ? String(localized: .notesStatusDone) : String(localized: .notesStatusPending),
                    subtitle: nil,
                    isDone: z.isCardSignDone
                )
                if let cur = z.bountyNum, let total = z.bountyTotal, total > 0 {
                    Divider().overlay(MiraSurface.hairline)
                    metricRow(
                        title: String(localized: .notesZzzHollowBounty),
                        value: "\(cur) / \(total)",
                        subtitle: nil,
                        isDone: cur >= total
                    )
                }
                if let cur = z.weeklyTaskCurrent, let total = z.weeklyTaskMax, total > 0 {
                    Divider().overlay(MiraSurface.hairline)
                    metricRow(
                        title: String(localized: .notesZzzRiduWeekly),
                        value: "\(cur) / \(total)",
                        subtitle: nil,
                        isDone: cur >= total
                    )
                }
            }
        }
    }

    private func metricRow(title: String, value: String, subtitle: String?, isDone: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isDone ? MiraSemanticColor.success : .primary)
                .miraMonospacedMetric()
        }
        .padding(.horizontal, MiraSpacing.medium)
        .padding(.vertical, MiraSpacing.small)
    }

    private func metadataFooter(snapshot: GameNoteSnapshot) -> some View {
        HStack {
            Spacer()
            Text(.notesUpdatedAt(snapshot.fetchedAt.formatted(date: .omitted, time: .shortened)))
                .miraMonospacedMetric()
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 4)
    }
}
