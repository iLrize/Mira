import Foundation
import MiraDomain
import MiraUI
import SwiftUI

/// 签到历史页：下方使用 3 槽位分页 `TabView` 消费横向滑动，避免 `DragGesture` 与系统右滑返回冲突。
public struct CheckinLogListView: View {
    let loadLogs: () async -> [CheckinLog]

    private let calendar = CheckinCalendarHelper.mondayFirstCalendar

    @State private var logs: [CheckinLog] = []
    /// 缓存聚合结果，避免每次切换日期或展开月历时反复 O(N) 重算全量日志分组。
    @State private var dayGroups: [CheckinLogDayGroup] = []
    @State private var summaryByDay: [Date: CheckinDaySummary] = [:]
    @State private var groupByDay: [Date: CheckinLogDayGroup] = [:]
    @State private var selectedDay: Date
    @State private var dayPageOffset: Int = 0
    @State private var pagerCommitTask: Task<Void, Never>?
    @State private var isMonthExpanded = false
    @State private var hasLoaded = false

    public init(loadLogs: @escaping () async -> [CheckinLog]) {
        self.loadLogs = loadLogs
        let cal = CheckinCalendarHelper.mondayFirstCalendar
        self._selectedDay = State(initialValue: cal.startOfDay(for: Date()))
    }

    private var todayStart: Date {
        calendar.startOfDay(for: Date())
    }

    private var canStepForward: Bool {
        selectedDay < todayStart
    }

    public var body: some View {
        VStack(spacing: 0) {
            CheckinCalendarHeaderView(
                calendar: calendar,
                todayStart: todayStart,
                summaryByDay: summaryByDay,
                selectedDay: $selectedDay,
                isMonthExpanded: $isMonthExpanded
            )
            .background(MiraSurface.canvas)

            Divider().overlay(MiraSurface.hairline)

            dayPagerView
        }
        .background(MiraSurface.canvas)
        .navigationTitle(.historyTitle)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            let loaded = await loadLogs()
            let grouped = CheckinLogDayGroup.group(loaded, calendar: calendar)
            logs = loaded
            dayGroups = grouped
            summaryByDay = CheckinCalendarHelper.daySummaryMap(from: grouped)
            groupByDay = Dictionary(uniqueKeysWithValues: grouped.map { ($0.dayStart, $0) })
            hasLoaded = true
        }
    }

    @ViewBuilder
    private var dayPagerView: some View {
        #if os(iOS)
            let prevDay = CheckinCalendarHelper.shiftDay(selectedDay, by: -1, maxDate: todayStart, calendar: calendar)
            let nextDay = CheckinCalendarHelper.shiftDay(selectedDay, by: 1, maxDate: todayStart, calendar: calendar)
            TabView(selection: $dayPageOffset) {
                dayDetailList(for: prevDay)
                    .tag(-1)
                dayDetailList(for: selectedDay)
                    .tag(0)
                if canStepForward {
                    dayDetailList(for: nextDay)
                        .tag(1)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // 让底部滚动内容延续到底栏之下，配合 contentMargins 避免悬浮底栏处被硬裁切。
            .ignoresSafeArea(.container, edges: .bottom)
            .onChange(of: selectedDay) { _, _ in
                pagerCommitTask?.cancel()
                pagerCommitTask = nil
                if dayPageOffset != 0 {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        dayPageOffset = 0
                    }
                }
            }
            .onChange(of: dayPageOffset) { _, newValue in
                guard newValue != 0 else { return }
                pagerCommitTask?.cancel()
                let targetDay = CheckinCalendarHelper.shiftDay(
                    selectedDay,
                    by: newValue,
                    maxDate: todayStart,
                    calendar: calendar
                )
                pagerCommitTask = Task {
                    try? await Task.sleep(for: .milliseconds(220))
                    guard !Task.isCancelled else { return }
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        selectedDay = targetDay
                        dayPageOffset = 0
                    }
                }
            }
        #else
            dayDetailList(for: selectedDay)
        #endif
    }

    private func dayDetailList(for day: Date) -> some View {
        let group = groupByDay[day]

        return List {
            Section {
                if !hasLoaded {
                    HStack(spacing: MiraSpacing.small) {
                        ProgressView()
                        Text(.historyLoading)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, MiraSpacing.medium)
                } else if let group, !group.logs.isEmpty {
                    ForEach(group.logs) { log in
                        logRow(log)
                    }
                } else {
                    VStack(spacing: MiraSpacing.xSmall) {
                        Text(logs.isEmpty ? String(localized: .historyEmptyAll) : String(localized: .historyEmptyDay))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let latestRecordedDay = dayGroups.first?.dayStart, latestRecordedDay != day {
                            Button(.historyJumpLatest(shortDateLabel(for: latestRecordedDay))) {
                                withAnimation(.snappy) {
                                    selectedDay = latestRecordedDay
                                }
                            }
                            .font(.caption.weight(.medium))
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, MiraSpacing.medium)
                }
            } header: {
                HStack(spacing: MiraSpacing.xSmall) {
                    Text(daySectionTitle(for: day))
                    Spacer()
                    if let group {
                        Text(.historyDaySucceeded(group.succeededCount, group.logs.count))
                            .font(.caption)
                            .foregroundStyle(group.hasAttention ? MiraSemanticColor.warning : .secondary)
                            .miraMonospacedMetric()
                    }
                }
            }
        }
        #if os(iOS)
            .listStyle(.insetGrouped)
            .contentMargins(.bottom, 84, for: .scrollContent)
        #endif
    }

    private func logRow(_ log: CheckinLog) -> some View {
        let accent =
            log.actionType == .bbsMission ? MiraSemanticColor.accent : MiraSemanticColor.gameAccent(for: log.game)
        let title = logRowTitle(for: log)

        return HStack(spacing: MiraSpacing.small) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(accent)
                .frame(width: 3, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(Self.timeFormatter.string(from: log.executedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .miraMonospacedMetric()
            }

            Spacer()

            StatusBadge(
                DomainDisplayFormatter.checkinLogStatus(log.status),
                tone: tone(for: log.status)
            )
        }
        .padding(.vertical, 2)
    }

    private func logRowTitle(for log: CheckinLog) -> String {
        switch log.actionType {
        case .bbsMission:
            return String(localized: .missionsTitle)
        case .resign:
            let gameName = DomainDisplayFormatter.gameName(log.game)
            let makeupLabel = String(localized: .checkinMakeupAction)
            if let nickname = log.roleNickname?.trimmingCharacters(in: .whitespacesAndNewlines), !nickname.isEmpty {
                return "\(gameName) · \(nickname) · \(makeupLabel)"
            }
            return "\(gameName) · \(makeupLabel)"
        case .sign:
            let gameName = DomainDisplayFormatter.gameName(log.game)
            if let nickname = log.roleNickname?.trimmingCharacters(in: .whitespacesAndNewlines),
                !nickname.isEmpty,
                nickname != gameName
            {
                return "\(gameName) · \(nickname)"
            }
            return gameName
        }
    }

    private func daySectionTitle(for date: Date) -> String {
        let base = Self.sectionDateFormatter.string(from: date)
        if calendar.isDateInToday(date) {
            return "\(base) · \(String(localized: .historyToday))"
        }
        if calendar.isDateInYesterday(date) {
            return "\(base) · \(String(localized: .historyYesterday))"
        }
        return "\(base) · \(Self.weekdayFormatter.string(from: date))"
    }

    private func shortDateLabel(for date: Date) -> String {
        Self.sectionDateFormatter.string(from: date)
    }

    private func tone(for status: CheckinLogStatus) -> StatusBadgeTone {
        switch status {
        case .succeeded, .alreadySigned: .success
        case .needsCaptcha: .warning
        case .failed: .error
        }
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let sectionDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("Md")
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.dateFormat = "EEE"
        return formatter
    }()
}
