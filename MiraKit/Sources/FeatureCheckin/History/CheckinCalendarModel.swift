import Foundation
import MiraDomain
import MiraUI

public nonisolated struct CheckinLogDayGroup: Identifiable, Sendable, Equatable {
    public let dayStart: Date
    public let logs: [CheckinLog]

    public var id: Date { dayStart }

    public var succeededCount: Int {
        logs.filter { $0.status == .succeeded || $0.status == .alreadySigned }.count
    }

    public var hasAttention: Bool {
        logs.contains { $0.status == .needsCaptcha || $0.status == .failed }
    }

    public static func group(
        _ logs: [CheckinLog],
        calendar: Calendar = CheckinCalendarHelper.mondayFirstCalendar
    ) -> [CheckinLogDayGroup] {
        var buckets: [Date: [CheckinLog]] = [:]
        for log in logs {
            let start = calendar.startOfDay(for: log.executedAt)
            buckets[start, default: []].append(log)
        }
        return
            buckets
            .map { dayStart, items in
                CheckinLogDayGroup(
                    dayStart: dayStart,
                    logs: items.sorted { $0.executedAt > $1.executedAt }
                )
            }
            .sorted { $0.dayStart > $1.dayStart }
    }
}

public nonisolated struct CheckinDaySummary: Sendable, Equatable {
    public let totalCount: Int
    public let succeededCount: Int
    public let hasAttention: Bool
}

/// 周一首日日历网格与日期偏移计算。
public nonisolated enum CheckinCalendarHelper {
    public static var mondayFirstCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    public static var weekdaySymbols: [String] {
        [
            String(localized: .weekdayMon),
            String(localized: .weekdayTue),
            String(localized: .weekdayWed),
            String(localized: .weekdayThu),
            String(localized: .weekdayFri),
            String(localized: .weekdaySat),
            String(localized: .weekdaySun),
        ]
    }

    public static func weekDays(
        containing date: Date,
        calendar: Calendar = mondayFirstCalendar
    ) -> [Date] {
        let dayStart = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: dayStart)
        // 公历 weekday: 周日=1, 周一=2, ..., 周六=7 → 转换为距本周一的偏移 0...6。
        let offsetFromMonday = (weekday - calendar.firstWeekday + 7) % 7
        guard let monday = calendar.date(byAdding: .day, value: -offsetFromMonday, to: dayStart) else {
            return [dayStart]
        }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
    }

    public static func monthGridDays(
        forMonthContaining date: Date,
        calendar: Calendar = mondayFirstCalendar
    ) -> [Date?] {
        let components = calendar.dateComponents([.year, .month], from: date)
        guard
            let monthStart = calendar.date(from: components),
            let dayRange = calendar.range(of: .day, in: .month, for: monthStart)
        else {
            return []
        }

        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leadingEmptyCount = (firstWeekday - calendar.firstWeekday + 7) % 7

        var slots: [Date?] = Array(repeating: nil, count: leadingEmptyCount)
        for offset in 0..<dayRange.count {
            if let day = calendar.date(byAdding: .day, value: offset, to: monthStart) {
                slots.append(calendar.startOfDay(for: day))
            }
        }
        let remainder = slots.count % 7
        if remainder != 0 {
            slots.append(contentsOf: Array(repeating: nil, count: 7 - remainder))
        }
        return slots
    }

    public static func shiftDay(
        _ date: Date,
        by days: Int,
        maxDate: Date? = nil,
        calendar: Calendar = mondayFirstCalendar
    ) -> Date {
        let base = calendar.startOfDay(for: date)
        let candidate = calendar.date(byAdding: .day, value: days, to: base) ?? base
        if let maxDate {
            let cap = calendar.startOfDay(for: maxDate)
            return min(candidate, cap)
        }
        return candidate
    }

    public static func shiftWeek(
        _ date: Date,
        by weeks: Int,
        maxDate: Date? = nil,
        calendar: Calendar = mondayFirstCalendar
    ) -> Date {
        shiftDay(date, by: weeks * 7, maxDate: maxDate, calendar: calendar)
    }

    public static func shiftMonth(
        _ date: Date,
        by months: Int,
        maxDate: Date? = nil,
        calendar: Calendar = mondayFirstCalendar
    ) -> Date {
        let base = calendar.startOfDay(for: date)
        let candidate = calendar.date(byAdding: .month, value: months, to: base) ?? base
        let normalized = calendar.startOfDay(for: candidate)
        if let maxDate {
            let cap = calendar.startOfDay(for: maxDate)
            return min(normalized, cap)
        }
        return normalized
    }

    public static func daySummaryMap(from groups: [CheckinLogDayGroup]) -> [Date: CheckinDaySummary] {
        var result: [Date: CheckinDaySummary] = [:]
        result.reserveCapacity(groups.count)
        for group in groups {
            result[group.dayStart] = CheckinDaySummary(
                totalCount: group.logs.count,
                succeededCount: group.succeededCount,
                hasAttention: group.hasAttention
            )
        }
        return result
    }
}
