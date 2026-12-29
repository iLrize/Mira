import AppIntents
import Foundation
import MiraDomain
import MiraUI
import SwiftUI
import WidgetKit

struct MultiGameNoteEntry: TimelineEntry {
    let date: Date
    let snapshots: [GameNoteSnapshot]
    let isStale: Bool
}

struct MultiGameNoteProvider: TimelineProvider {
    func placeholder(in context: Context) -> MultiGameNoteEntry {
        MultiGameNoteEntry(
            date: Date(),
            snapshots: WidgetRuntime.placeholderSnapshots(),
            isStale: false
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (MultiGameNoteEntry) -> Void) {
        if context.isPreview {
            completion(
                MultiGameNoteEntry(
                    date: Date(),
                    snapshots: WidgetRuntime.placeholderSnapshots(),
                    isStale: false
                )
            )
            return
        }
        let maxCount = context.family == .systemLarge ? 6 : 3
        Task {
            let result = await WidgetRuntime.fetchMultiSnapshots(
                limit: maxCount,
                triggerSilentCheckin: false
            )
            completion(MultiGameNoteEntry(date: Date(), snapshots: result.snapshots, isStale: result.isStale))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MultiGameNoteEntry>) -> Void) {
        let maxCount = context.family == .systemLarge ? 6 : 3
        Task {
            let now = Date()
            let result = await WidgetRuntime.fetchMultiSnapshots(
                limit: maxCount,
                triggerSilentCheckin: true
            )
            guard !result.snapshots.isEmpty else {
                let entry = MultiGameNoteEntry(date: now, snapshots: [], isStale: false)
                completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(30 * 60))))
                return
            }

            var dates: [Date] = [now]
            for step in 1...12 {
                dates.append(now.addingTimeInterval(TimeInterval(step * 15 * 60)))
            }
            for item in result.snapshots {
                let fullDate = item.fullRecoveryDate
                if fullDate > now && fullDate < now.addingTimeInterval(3 * 3_600) {
                    dates.append(fullDate)
                }
            }
            let sortedUniqueDates = Array(Set(dates)).sorted()
            let entries = sortedUniqueDates.map { date in
                MultiGameNoteEntry(date: date, snapshots: result.snapshots, isStale: result.isStale)
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(45 * 60))))
        }
    }
}

struct MultiGameNoteWidget: Widget {
    let kind = "site.lrize.mira.widget.multiNote"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MultiGameNoteProvider()) { entry in
            MultiGameNoteWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: .widgetMultiDisplayName))
        .description(String(localized: .widgetMultiDescription))
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
