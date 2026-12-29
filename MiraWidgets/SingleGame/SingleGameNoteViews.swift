import AppIntents
import Foundation
import MiraDomain
import MiraUI
import SwiftUI
import WidgetKit

/// 单游戏实时便笺小组件视图（桌面小/中 + 锁屏圆形/矩形）。
struct SingleGameNoteWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    let entry: SingleGameNoteEntry

    var body: some View {
        let deepLink =
            entry.snapshot.flatMap { MiraDeepLink.notesURL(game: $0.game, uid: $0.roleUID) }
            ?? MiraDeepLink.todayURL

        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            case .accessoryCircular:
                circularAccessoryView
            case .accessoryRectangular:
                rectangularAccessoryView
            default:
                smallView
            }
        }
        .widgetURL(deepLink)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    @ViewBuilder
    private var widgetBackground: some View {
        if family == .accessoryCircular || family == .accessoryRectangular {
            Color.clear
        } else if renderingMode == .fullColor, let game = entry.snapshot?.game {
            let accent = MiraSemanticColor.gameAccent(for: game)
            LinearGradient(
                colors: [accent.opacity(0.11), Color(.secondarySystemGroupedBackground)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            Color(.secondarySystemGroupedBackground)
        }
    }

    // MARK: - 小号（2×2）单游戏主表盘

    @ViewBuilder
    private var smallView: some View {
        if let snapshot = entry.snapshot {
            let accent = MiraSemanticColor.gameAccent(for: snapshot.game)
            let current = snapshot.projectedPrimaryValue(at: entry.date)
            let ratio = snapshot.progressRatio(at: entry.date)
            let isNearFull = ratio >= 0.9
            let activeTint = isNearFull ? MiraSemanticColor.warning : accent

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(accent)
                        .frame(width: 6, height: 6)
                        .widgetAccentable()
                    Text(DomainDisplayFormatter.compactGameName(snapshot.game))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Button(intent: RefreshNotesWidgetIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(verbatim: "\(current)")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isNearFull ? MiraSemanticColor.warning : .primary)
                            .widgetAccentable(isNearFull)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text(verbatim: "/\(snapshot.maxPrimaryValue)")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    if case .starRail(let sr) = snapshot, sr.currentReserveStamina > 0 {
                        Text(.widgetReservePlus(sr.currentReserveStamina))
                            .font(.caption2.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } else {
                        Text(DomainDisplayFormatter.notePrimaryResourceName(for: snapshot.game))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer(minLength: 6)

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(0.09))
                        Capsule(style: .continuous)
                            .fill(activeTint)
                            .frame(width: max(ratio > 0 ? 6 : 0, proxy.size.width * ratio))
                            .widgetAccentable()
                    }
                }
                .frame(height: 6)

                HStack(spacing: 4) {
                    Text(DomainDisplayFormatter.noteFullClock(for: snapshot, at: entry.date))
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(snapshot.isFull(at: entry.date) ? MiraSemanticColor.warning : .secondary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if entry.isStale {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.top, 7)
            }
            .padding(2)
        } else {
            emptyWidgetPlaceholder
        }
    }

    // MARK: - 中号（4×2）单游戏完整便笺

    @ViewBuilder
    private var mediumView: some View {
        if let snapshot = entry.snapshot {
            let accent = MiraSemanticColor.gameAccent(for: snapshot.game)
            let current = snapshot.projectedPrimaryValue(at: entry.date)
            let ratio = snapshot.progressRatio(at: entry.date)
            let isNearFull = ratio >= 0.9
            let activeTint = isNearFull ? MiraSemanticColor.warning : accent

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(accent)
                            .frame(width: 6.5, height: 6.5)
                            .widgetAccentable()
                        Text(DomainDisplayFormatter.compactGameName(snapshot.game))
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    Text(snapshot.roleNickname.isEmpty ? snapshot.roleUID : snapshot.roleNickname)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .padding(.top, 1)

                    Spacer(minLength: 4)

                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(verbatim: "\(current)")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isNearFull ? MiraSemanticColor.warning : .primary)
                            .widgetAccentable(isNearFull)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text(verbatim: "/\(snapshot.maxPrimaryValue)")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(0.09))
                            Capsule(style: .continuous)
                                .fill(activeTint)
                                .frame(width: max(ratio > 0 ? 6 : 0, proxy.size.width * ratio))
                                .widgetAccentable()
                        }
                    }
                    .frame(height: 6)
                    .padding(.top, 6)

                    Text(
                        verbatim: snapshot.isFull(at: entry.date)
                            ? String(localized: .widgetRecoveryFull)
                            : "\(DomainDisplayFormatter.noteRemainingShort(for: snapshot, at: entry.date)) · \(DomainDisplayFormatter.noteFullClock(for: snapshot, at: entry.date))"
                    )
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(snapshot.isFull(at: entry.date) ? MiraSemanticColor.warning : .secondary)
                    .lineLimit(1)
                    .padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 1)
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(.widgetDailies)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                        Spacer()
                        if entry.isStale {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        Button(intent: RefreshNotesWidgetIntent()) {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 4)

                    VStack(spacing: 7) {
                        ForEach(secondaryRows(for: snapshot), id: \.label) { item in
                            HStack(spacing: 6) {
                                Text(item.label)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(item.value)
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(item.isDone ? MiraSemanticColor.success : .primary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(2)
        } else {
            emptyWidgetPlaceholder
        }
    }

    // MARK: - 锁屏小组件（圆形 / 矩形）

    @ViewBuilder
    private var circularAccessoryView: some View {
        if let snapshot = entry.snapshot {
            let current = snapshot.projectedPrimaryValue(at: entry.date)
            let maxVal = Double(max(1, snapshot.maxPrimaryValue))
            Gauge(value: Double(current), in: 0...maxVal) {
                Text(singleCharGameMark(snapshot.game))
                    .font(.caption2.weight(.semibold))
            } currentValueLabel: {
                Text(verbatim: "\(current)")
                    .font(.system(.body, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
            }
            .gaugeStyle(.accessoryCircular)
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "bolt.slash")
                    .font(.caption)
            }
        }
    }

    @ViewBuilder
    private var rectangularAccessoryView: some View {
        if let snapshot = entry.snapshot {
            let current = snapshot.projectedPrimaryValue(at: entry.date)
            let maxVal = Double(max(1, snapshot.maxPrimaryValue))
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(DomainDisplayFormatter.compactGameName(snapshot.game))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    Text(verbatim: "\(current)/\(snapshot.maxPrimaryValue)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                }
                Gauge(value: Double(current), in: 0...maxVal) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryLinear)
                .labelsHidden()
                Text(DomainDisplayFormatter.noteFullClock(for: snapshot, at: entry.date))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(.widgetBrandTitle)
                    .font(.caption.weight(.semibold))
                Text(.widgetEmptyAddAccount)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var emptyWidgetPlaceholder: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "bolt.circle")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text(.widgetEmptyTitle)
                .font(.caption.weight(.semibold))
            Text(.widgetEmptySingleHint)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(2)
    }

    private func secondaryRows(for snapshot: GameNoteSnapshot) -> [(label: String, value: String, isDone: Bool)] {
        switch snapshot {
        case .genshin(let g):
            var rows: [(String, String, Bool)] = [
                (
                    String(localized: .widgetGenshinCommissions), "\(g.finishedTaskNum)/\(g.totalTaskNum)",
                    g.finishedTaskNum >= g.totalTaskNum
                ),
                (String(localized: .widgetGenshinRealmCurrency), "\(g.currentHomeCoin)/\(g.maxHomeCoin)", false),
                (
                    String(localized: .widgetGenshinExpeditions), "\(g.currentExpeditionNum)/\(g.maxExpeditionNum)",
                    g.currentExpeditionNum >= g.maxExpeditionNum
                ),
            ]
            if let cur = g.weekActiveCurrent, let total = g.weekActiveTotal, total > 0 {
                rows.append((String(localized: .widgetWeekly), "\(cur)/\(total)", cur >= total))
            }
            return rows

        case .starRail(let sr):
            var rows: [(String, String, Bool)] = [
                (
                    String(localized: .widgetStarrailTraining), "\(sr.currentTrainScore)/\(sr.maxTrainScore)",
                    sr.currentTrainScore >= sr.maxTrainScore
                ),
                (
                    String(localized: .widgetStarrailSimUniverse), "\(sr.currentRogueScore)/\(sr.maxRogueScore)",
                    sr.currentRogueScore >= sr.maxRogueScore
                ),
                (
                    String(localized: .widgetStarrailAssignments),
                    "\(sr.acceptedExpeditionNum)/\(sr.totalExpeditionNum)",
                    sr.acceptedExpeditionNum >= sr.totalExpeditionNum
                ),
            ]
            if sr.currentReserveStamina > 0 {
                rows.append((String(localized: .widgetStarrailReserve), "+\(sr.currentReserveStamina)", false))
            }
            return rows

        case .zzz(let z):
            var rows: [(String, String, Bool)] = [
                (
                    String(localized: .widgetZzzEngagement), "\(z.currentVitality)/\(z.maxVitality)",
                    z.currentVitality >= z.maxVitality
                ),
                (
                    String(localized: .widgetZzzVideoStore),
                    z.isVHSSaleDone ? String(localized: .widgetZzzVideoOpen) : String(localized: .widgetZzzVideoClosed),
                    z.isVHSSaleDone
                ),
                (
                    String(localized: .widgetZzzScratchCard),
                    z.isCardSignDone ? String(localized: .widgetStatusDone) : String(localized: .widgetStatusPending),
                    z.isCardSignDone
                ),
            ]
            if let cur = z.bountyNum, let total = z.bountyTotal, total > 0 {
                rows.append((String(localized: .widgetZzzHollowZero), "\(cur)/\(total)", cur >= total))
            }
            return rows
        }
    }

    private func singleCharGameMark(_ game: GameID) -> String {
        switch game {
        case .genshin: String(localized: .widgetBadgeGenshin)
        case .starRail: String(localized: .widgetBadgeStarrail)
        case .zzz: String(localized: .widgetBadgeZzz)
        default: "M"
        }
    }
}
