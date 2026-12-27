import Foundation
import MiraDomain
import MiraUI
import SwiftUI

/// 可展开周/月日历面板：默认单行周历，支持左右翻页与下拉展开整月。
struct CheckinCalendarHeaderView: View {
    let calendar: Calendar
    let todayStart: Date
    let summaryByDay: [Date: CheckinDaySummary]
    @Binding var selectedDay: Date
    @Binding var isMonthExpanded: Bool

    private var canStepPeriodForward: Bool {
        if isMonthExpanded {
            let selectedMonth = calendar.dateComponents([.year, .month], from: selectedDay)
            let currentMonth = calendar.dateComponents([.year, .month], from: todayStart)
            return (selectedMonth.year ?? 0, selectedMonth.month ?? 0)
                < (currentMonth.year ?? 0, currentMonth.month ?? 0)
        }
        let currentWeek = CheckinCalendarHelper.weekDays(containing: todayStart, calendar: calendar)
        let selectedWeek = CheckinCalendarHelper.weekDays(containing: selectedDay, calendar: calendar)
        return (selectedWeek.first ?? selectedDay) < (currentWeek.first ?? todayStart)
    }

    var body: some View {
        VStack(spacing: MiraSpacing.xSmall) {
            HStack(spacing: MiraSpacing.small) {
                Button {
                    stepPeriod(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Button {
                    withAnimation(.snappy) {
                        isMonthExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(Self.monthTitleFormatter.string(from: selectedDay))
                            .font(.subheadline.weight(.semibold))
                            .miraMonospacedMetric()
                        Image(systemName: isMonthExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    stepPeriod(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(canStepPeriodForward ? .secondary : .quaternary)
                .disabled(!canStepPeriodForward)

                Spacer()

                if !calendar.isDate(selectedDay, inSameDayAs: todayStart) {
                    Button(.historyToday) {
                        withAnimation(.snappy) {
                            selectedDay = todayStart
                        }
                    }
                    .font(.caption.weight(.medium))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .padding(.horizontal, MiraSpacing.medium)
            .padding(.top, MiraSpacing.xSmall)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7),
                spacing: 0
            ) {
                ForEach(CheckinCalendarHelper.weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, MiraSpacing.small)

            calendarGrid
                .padding(.horizontal, MiraSpacing.small)
                .contentShape(Rectangle())
                .highPriorityGesture(calendarSwipeGesture)

            Button {
                withAnimation(.snappy) {
                    isMonthExpanded.toggle()
                }
            } label: {
                Capsule(style: .continuous)
                    .fill(Color.secondary.opacity(0.28))
                    .frame(width: 34, height: 4)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                isMonthExpanded ? String(localized: .historyCollapseWeek) : String(localized: .historyExpandMonth))
        }
    }

    @ViewBuilder
    private var calendarGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

        if isMonthExpanded {
            let slots = CheckinCalendarHelper.monthGridDays(forMonthContaining: selectedDay, calendar: calendar)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(slots.enumerated()), id: \.offset) { _, date in
                    if let date {
                        calendarDayCell(date)
                    } else {
                        Color.clear
                            .frame(height: 38)
                    }
                }
            }
        } else {
            let week = CheckinCalendarHelper.weekDays(containing: selectedDay, calendar: calendar)
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(week, id: \.self) { date in
                    calendarDayCell(date)
                }
            }
        }
    }

    private func calendarDayCell(_ date: Date) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDay)
        let isToday = calendar.isDate(date, inSameDayAs: todayStart)
        let isFuture = date > todayStart
        let summary = summaryByDay[date]
        let dayNumber = calendar.component(.day, from: date)

        return Button {
            withAnimation(.snappy) {
                selectedDay = date
            }
        } label: {
            VStack(spacing: 3) {
                Text(verbatim: "\(dayNumber)")
                    .font(.subheadline.weight(isSelected || isToday ? .semibold : .regular))
                    .miraMonospacedMetric()
                    .foregroundStyle(
                        isSelected
                            ? Color.white
                            : (isFuture
                                ? Color.secondary.opacity(0.35) : (isToday ? MiraSemanticColor.accent : .primary))
                    )
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(isSelected ? MiraSemanticColor.accent : Color.clear)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                !isSelected && isToday ? MiraSemanticColor.accent.opacity(0.55) : Color.clear,
                                lineWidth: 1.2
                            )
                    )

                Circle()
                    .fill(dotColor(for: summary, isSelected: isSelected))
                    .frame(width: 4.5, height: 4.5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
    }

    private func dotColor(for summary: CheckinDaySummary?, isSelected: Bool) -> Color {
        guard let summary, summary.totalCount > 0 else {
            return .clear
        }
        if summary.hasAttention {
            return MiraSemanticColor.warning
        }
        return isSelected ? MiraSemanticColor.accent : MiraSemanticColor.success
    }

    /// 忽略屏幕最左 36pt 区域起滑，避免截胡系统边缘右滑返回手势。
    private var calendarSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard value.startLocation.x > 36 else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if abs(dx) > abs(dy) * 1.2 {
                    if dx > 30 {
                        stepPeriod(by: -1)
                    } else if dx < -30, canStepPeriodForward {
                        stepPeriod(by: 1)
                    }
                } else if abs(dy) > 36 {
                    withAnimation(.snappy) {
                        if dy > 0 && !isMonthExpanded {
                            isMonthExpanded = true
                        } else if dy < 0 && isMonthExpanded {
                            isMonthExpanded = false
                        }
                    }
                }
            }
    }

    private func stepPeriod(by delta: Int) {
        withAnimation(.snappy) {
            if isMonthExpanded {
                selectedDay = CheckinCalendarHelper.shiftMonth(
                    selectedDay,
                    by: delta,
                    maxDate: todayStart,
                    calendar: calendar
                )
            } else {
                selectedDay = CheckinCalendarHelper.shiftWeek(
                    selectedDay,
                    by: delta,
                    maxDate: todayStart,
                    calendar: calendar
                )
            }
        }
    }

    private static let monthTitleFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("yMMMM")
        return formatter
    }()
}
