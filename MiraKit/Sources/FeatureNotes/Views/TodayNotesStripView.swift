import Foundation
import MiraDomain
import MiraUI
import SwiftUI

/// 「今日」Tab 顶部的跨游戏实时体力横向摘要条。
public struct TodayNotesStripView: View {
    @Bindable var viewModel: NotesWorkspaceViewModel
    let onSelectRole: (GameRole) -> Void

    @State private var showingManageSheet = false

    public init(
        viewModel: NotesWorkspaceViewModel,
        onSelectRole: @escaping (GameRole) -> Void
    ) {
        self.viewModel = viewModel
        self.onSelectRole = onSelectRole
    }

    public var body: some View {
        if !viewModel.allNoteRoles.isEmpty {
            VStack(alignment: .leading, spacing: MiraSpacing.xSmall) {
                HStack(spacing: MiraSpacing.small) {
                    Text(.notesTitle)
                        .font(.headline)
                    Spacer()

                    Button(.commonEdit) {
                        showingManageSheet = true
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)

                    if !viewModel.noteRoles.isEmpty {
                        Button {
                            Task { await viewModel.refreshAllRoles() }
                        } label: {
                            if viewModel.isRefreshingAll {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline)
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .disabled(viewModel.isRefreshingAll)
                    }
                }

                if viewModel.noteRoles.isEmpty {
                    SurfaceCard(padding: MiraSpacing.small) {
                        HStack {
                            Text(.notesStripAllHidden)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(.notesStripManage) {
                                showingManageSheet = true
                            }
                            .font(.caption.weight(.medium))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: MiraSpacing.small) {
                                ForEach(viewModel.noteRoles) { role in
                                    let snapshot = viewModel.snapshot(for: role)
                                    let key = GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)
                                    Button {
                                        onSelectRole(role)
                                    } label: {
                                        compactNoteCard(
                                            role: role,
                                            snapshot: snapshot,
                                            isLoading: viewModel.loadingKeys.contains(key),
                                            now: context.date
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showingManageSheet) {
                TodayNotesManageSheet(
                    roles: viewModel.allNoteRoles,
                    hiddenKeys: viewModel.hiddenRoleKeys,
                    identitySubtitle: { role in
                        viewModel.roleIdentitySubtitle(for: role)
                    },
                    onSave: { keys, hidden in
                        await viewModel.saveDisplayPreferences(orderedKeys: keys, hiddenKeys: hidden)
                    },
                    onReset: {
                        await viewModel.resetDisplayPreferences()
                    }
                )
            }
        }
    }

    private func compactNoteCard(
        role: GameRole,
        snapshot: GameNoteSnapshot?,
        isLoading: Bool,
        now: Date
    ) -> some View {
        let ratio = snapshot?.progressRatio(at: now) ?? 0
        let isFull = snapshot?.isFull(at: now) ?? false
        let identity = viewModel.roleIdentitySubtitle(for: role)
        let barColor: Color = isFull ? MiraSemanticColor.warning : Color.primary.opacity(0.75)

        return SurfaceCard(padding: MiraSpacing.small) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(MiraSemanticColor.gameAccent(for: role.game))
                        .frame(width: 3, height: 26)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(DomainDisplayFormatter.compactGameName(role.game))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(identity)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if isLoading {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let snapshot {
                        Text(DomainDisplayFormatter.noteRemainingShort(for: snapshot, at: now))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(isFull ? MiraSemanticColor.warning : .secondary)
                            .miraMonospacedMetric()
                    }
                }

                if let snapshot {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(verbatim: "\(snapshot.projectedPrimaryValue(at: now))")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)
                            .miraMonospacedMetric()
                        Text(verbatim: "/ \(snapshot.maxPrimaryValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    }

                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(MiraSurface.elevated)
                            Capsule(style: .continuous)
                                .fill(barColor)
                                .frame(width: max(ratio > 0 ? 4 : 0, proxy.size.width * ratio))
                        }
                    }
                    .frame(height: 4)

                    Text(secondaryFootline(snapshot: snapshot, now: now))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .miraMonospacedMetric()
                } else {
                    Text(verbatim: "-- / --")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .miraMonospacedMetric()
                    Capsule(style: .continuous)
                        .fill(MiraSurface.elevated)
                        .frame(height: 4)
                    Text(.notesStripTapFetch)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(width: 164)
    }

    private func secondaryFootline(snapshot: GameNoteSnapshot, now: Date) -> String {
        switch snapshot {
        case .genshin(let g):
            return String(localized: .notesStripGenshinLine(g.finishedTaskNum, g.totalTaskNum, g.currentHomeCoin))
        case .starRail(let sr):
            if sr.currentReserveStamina > 0 {
                return String(localized: .notesStripStarrailReserveLine(sr.currentReserveStamina, sr.currentTrainScore))
            }
            return String(localized: .notesStripStarrailTrainingLine(sr.currentTrainScore, sr.maxTrainScore))
        case .zzz(let z):
            return String(
                localized: .notesStripZzzLine(
                    z.currentVitality, z.maxVitality, DomainDisplayFormatter.noteFullClock(for: snapshot, at: now)))
        }
    }
}
