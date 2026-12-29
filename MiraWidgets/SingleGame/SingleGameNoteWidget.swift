import AppIntents
import Foundation
import MiraDomain
import MiraUI
import SwiftUI
import WidgetKit

struct SingleGameNoteEntry: TimelineEntry {
    let date: Date
    let snapshot: GameNoteSnapshot?
    let isStale: Bool
}

struct SingleGameNoteProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SingleGameNoteEntry {
        SingleGameNoteEntry(
            date: Date(),
            snapshot: WidgetRuntime.placeholderSnapshots().first,
            isStale: false
        )
    }

    func snapshot(for configuration: SingleGameWidgetConfigIntent, in context: Context) async -> SingleGameNoteEntry {
        if context.isPreview {
            let game = configuration.role?.game ?? .genshin
            let sample =
                WidgetRuntime.placeholderSnapshots().first { $0.game == game }
                ?? WidgetRuntime.placeholderSnapshots().first
            return SingleGameNoteEntry(date: Date(), snapshot: sample, isStale: false)
        }
        let result = await WidgetRuntime.fetchSingleSnapshot(
            roleID: configuration.role?.id,
            triggerSilentCheckin: false
        )
        return SingleGameNoteEntry(date: Date(), snapshot: result.snapshot, isStale: result.isStale)
    }

    func timeline(
        for configuration: SingleGameWidgetConfigIntent,
        in context: Context
    ) async -> Timeline<SingleGameNoteEntry> {
        let now = Date()
        let result = await WidgetRuntime.fetchSingleSnapshot(
            roleID: configuration.role?.id,
            triggerSilentCheckin: true
        )

        guard let snapshot = result.snapshot else {
            let retryDate = now.addingTimeInterval(30 * 60)
            return Timeline(
                entries: [SingleGameNoteEntry(date: now, snapshot: nil, isStale: false)],
                policy: .after(retryDate)
            )
        }

        // 每 15 分钟生成一个本地推算节点（共 3 小时）并精确包含回满时刻，减少无效网络请求的同时保持读数实时。
        var dates: [Date] = [now]
        for step in 1...12 {
            dates.append(now.addingTimeInterval(TimeInterval(step * 15 * 60)))
        }
        let fullDate = snapshot.fullRecoveryDate
        if fullDate > now && fullDate < now.addingTimeInterval(3 * 3_600) {
            dates.append(fullDate)
        }
        let sortedUniqueDates = Array(Set(dates)).sorted()
        let entries = sortedUniqueDates.map { date in
            SingleGameNoteEntry(date: date, snapshot: snapshot, isStale: result.isStale)
        }
        let nextNetworkRefresh = now.addingTimeInterval(45 * 60)
        return Timeline(entries: entries, policy: .after(nextNetworkRefresh))
    }
}

struct SingleGameNoteWidget: Widget {
    let kind = "site.lrize.mira.widget.singleNote"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SingleGameWidgetConfigIntent.self,
            provider: SingleGameNoteProvider()
        ) { entry in
            SingleGameNoteWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: .widgetSingleDisplayName))
        .description(String(localized: .widgetSingleDescription))
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
        ])
    }
}
