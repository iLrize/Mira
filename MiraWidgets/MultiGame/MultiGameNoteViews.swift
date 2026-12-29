import AppIntents
import Foundation
import MiraDomain
import MiraUI
import SwiftUI
import WidgetKit

/// 多游戏聚合实时便笺小组件视图（中号 3 项 / 大号 6 项）。
struct MultiGameNoteWidgetView: View {
    @Environment(\.widgetFamily) private var family

    let entry: MultiGameNoteEntry

    private var maxRows: Int {
        family == .systemLarge ? 6 : 3
    }

    var body: some View {
        let visibleSnapshots = Array(entry.snapshots.prefix(maxRows))
        let duplicateGames = Set(
            Dictionary(grouping: visibleSnapshots, by: \.game)
                .filter { $0.value.count > 1 }
                .keys
        )

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(.widgetMultiHeader)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                if entry.isStale {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button(intent: RefreshNotesWidgetIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 6)

            if visibleSnapshots.isEmpty {
                Spacer()
                Text(.widgetEmptyMultiHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visibleSnapshots.enumerated()), id: \.element.id) { index, snapshot in
                        let rowURL =
                            MiraDeepLink.notesURL(game: snapshot.game, uid: snapshot.roleUID)
                            ?? MiraDeepLink.todayURL
                        if let rowURL {
                            Link(destination: rowURL) {
                                compactGameRow(
                                    snapshot: snapshot,
                                    showNickname: duplicateGames.contains(snapshot.game)
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            compactGameRow(
                                snapshot: snapshot,
                                showNickname: duplicateGames.contains(snapshot.game)
                            )
                        }
                        if index + 1 < visibleSnapshots.count {
                            Divider()
                                .opacity(0.4)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(2)
        .containerBackground(for: .widget) {
            Color(.secondarySystemGroupedBackground)
        }
    }

    private func compactGameRow(snapshot: GameNoteSnapshot, showNickname: Bool) -> some View {
        let accent = MiraSemanticColor.gameAccent(for: snapshot.game)
        let current = snapshot.projectedPrimaryValue(at: entry.date)
        let ratio = snapshot.progressRatio(at: entry.date)
        let isNearFull = ratio >= 0.9
        let barColor = isNearFull ? MiraSemanticColor.warning : accent

        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(accent)
                .frame(width: 3, height: 24)
                .widgetAccentable()

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(DomainDisplayFormatter.compactGameName(snapshot.game))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if showNickname, !snapshot.roleNickname.isEmpty {
                        Text(snapshot.roleNickname)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(DomainDisplayFormatter.noteRemainingShort(for: snapshot, at: entry.date))
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(snapshot.isFull(at: entry.date) ? MiraSemanticColor.warning : .secondary)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(0.09))
                        Capsule(style: .continuous)
                            .fill(barColor)
                            .frame(width: max(ratio > 0 ? 5 : 0, proxy.size.width * ratio))
                            .widgetAccentable()
                    }
                }
                .frame(height: 4.5)
            }

            HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                Text(verbatim: "\(current)")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(isNearFull ? MiraSemanticColor.warning : .primary)
                    .widgetAccentable(isNearFull)
                Text(verbatim: "/\(snapshot.maxPrimaryValue)")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 60, alignment: .trailing)
        }
        .padding(.vertical, family == .systemLarge ? 9 : 6)
        .contentShape(Rectangle())
    }
}
