import Foundation
import MiraDomain
import MiraUI
import Testing

@testable import FeatureCheckin

@Suite("FeatureCheckin 批量队列与日历通知契约验证")
struct FeatureCheckinTests {
    @Test("CNMissionsAvailabilityEvaluator 在模块内部准确区分国服完整授权与降级边界")
    func cnMissionsAvailability() {
        let device = AccountDeviceState(
            templateID: UUID(),
            platform: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore",
            porteDeviceID: "00000000-0000-0000-0000-000000000001",
            bbsDeviceID: "00000000-0000-0000-0000-000000000001",
            seedID: "1234567890abcd",
            seedTime: "1766880000000",
            deviceFP: "38d818dc80f91"
        )
        let cnFull = AccountSession(
            regionContext: .cn,
            aid: "1001",
            mid: "mid_cn",
            displayName: "138****8000",
            credentialTier: .fullSToken,
            deviceState: device
        )
        let osWeb = AccountSession(
            regionContext: .os(passportRegion: .sg),
            aid: "2002",
            mid: "mid_os",
            displayName: "u***@example.com",
            credentialTier: .webCookieOnly,
            deviceState: device
        )
        var cnWeb = cnFull
        cnWeb.credentialTier = .webCookieOnly

        #expect(CNMissionsAvailabilityEvaluator.evaluate(session: cnFull) == .available)
        #expect(
            CNMissionsAvailabilityEvaluator.evaluate(session: osWeb)
                == .unavailable(reason: .unsupportedRegion, canUpgradeByQR: false)
        )
        #expect(
            CNMissionsAvailabilityEvaluator.evaluate(session: cnWeb)
                == .unavailable(reason: .requiresFullAuth, canUpgradeByQR: true)
        )
    }

    @Test("原生签到通知策略矩阵与标题、摘要格式化符合预期")
    @MainActor
    func notificationDeliveryPolicyAndSummary() {
        let allOK = CheckinBatchSummary(succeededCount: 2, alreadySignedCount: 1, needsCaptchaCount: 0, failedCount: 0)
        let withCaptcha = CheckinBatchSummary(
            succeededCount: 1,
            alreadySignedCount: 0,
            needsCaptchaCount: 1,
            failedCount: 0
        )
        let withFailure = CheckinBatchSummary(
            succeededCount: 1,
            alreadySignedCount: 0,
            needsCaptchaCount: 0,
            failedCount: 1
        )

        #expect(CheckinNotificationService.shouldDeliver(mode: .all, summary: allOK))
        #expect(!CheckinNotificationService.shouldDeliver(mode: .issuesOnly, summary: allOK))
        #expect(CheckinNotificationService.shouldDeliver(mode: .issuesOnly, summary: withCaptcha))
        #expect(CheckinNotificationService.shouldDeliver(mode: .issuesOnly, summary: withFailure))
        #expect(!CheckinNotificationService.shouldDeliver(mode: .off, summary: withCaptcha))
        #expect(!CheckinNotificationService.shouldDeliver(mode: .off, summary: withFailure))

        #expect(
            CheckinNotificationService.notificationTitle(for: allOK) == String(localized: .checkinNotifyTitleCompleted))
        #expect(
            CheckinNotificationService.notificationTitle(for: withCaptcha)
                == String(localized: .checkinNotifyTitleCaptcha))
        #expect(
            CheckinNotificationService.notificationTitle(for: withFailure)
                == String(localized: .checkinNotifyTitleFailed))

        #expect(
            CheckinNotificationService.formatSummaryMessage(allOK)
                == "\(String(localized: .checkinSummarySucceeded(2))) · \(String(localized: .checkinSummaryAlreadySigned(1)))"
        )
        #expect(
            CheckinNotificationService.formatSummaryMessage(withCaptcha)
                == "\(String(localized: .checkinSummarySucceeded(1))) · \(String(localized: .checkinSummaryNeedsCaptcha(1)))"
        )
        #expect(DailyCheckinIntent().returnSummary == false)
    }

    @Test("CheckinLogDayGroup 按自然日降序聚合并准确汇总成功数与异常状态")
    func checkinLogDayGrouping() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3_600) ?? .current
        let day1Morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 8, minute: 0))!
        let day1Night = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 21, minute: 0))!
        let day2Morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 0))!
        let accountID = UUID()

        let logs = [
            CheckinLog(
                accountID: accountID,
                game: .genshin,
                actionType: .sign,
                status: .succeeded,
                executedAt: day1Morning
            ),
            CheckinLog(
                accountID: accountID,
                game: .zzz,
                actionType: .sign,
                status: .needsCaptcha,
                executedAt: day1Night
            ),
            CheckinLog(
                accountID: accountID,
                game: .starRail,
                actionType: .sign,
                status: .alreadySigned,
                executedAt: day2Morning
            ),
        ]

        let groups = CheckinLogDayGroup.group(logs, calendar: calendar)
        #expect(groups.count == 2)
        #expect(groups[0].logs.count == 1)
        #expect(groups[0].succeededCount == 1)
        #expect(!groups[0].hasAttention)
        #expect(groups[1].logs.count == 2)
        #expect(groups[1].succeededCount == 1)
        #expect(groups[1].hasAttention)
        #expect(groups[1].logs.first?.game == .zzz)
    }

    @Test("CheckinCalendarHelper 周一首日周历、整月 7 列网格对齐与日期翻页边界准确")
    func checkinCalendarGridAndNavigation() throws {
        var calendar = CheckinCalendarHelper.mondayFirstCalendar
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3_600) ?? .current

        // 2026-12-29 为星期二：本周应为 12/28（周一）至 2027-01-03（周日）。
        let tuesday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 15)))
        let week = CheckinCalendarHelper.weekDays(containing: tuesday, calendar: calendar)
        #expect(week.count == 7)
        #expect(calendar.component(.day, from: try #require(week.first)) == 28)
        #expect(calendar.component(.month, from: try #require(week.last)) == 1)
        #expect(calendar.component(.day, from: try #require(week.last)) == 3)

        // 2026-12-01 为星期二：周一首日网格前导补 1 个 nil，31 天 + 末尾补 3 个 nil = 35 格。
        let monthSlots = CheckinCalendarHelper.monthGridDays(forMonthContaining: tuesday, calendar: calendar)
        #expect(monthSlots.count == 35)
        #expect(monthSlots[0] == nil)
        #expect(calendar.component(.day, from: try #require(monthSlots[1])) == 1)
        #expect(calendar.component(.day, from: try #require(monthSlots[31])) == 31)
        #expect(monthSlots[32] == nil)

        // 未来日期应被 maxDate 截断，不允许越界。
        let clampedNext = CheckinCalendarHelper.shiftDay(tuesday, by: 5, maxDate: tuesday, calendar: calendar)
        #expect(calendar.isDate(clampedNext, inSameDayAs: tuesday))

        let prevDay = CheckinCalendarHelper.shiftDay(tuesday, by: -1, maxDate: tuesday, calendar: calendar)
        #expect(calendar.component(.day, from: prevDay) == 28)

        let prevMonth = CheckinCalendarHelper.shiftMonth(tuesday, by: -1, maxDate: tuesday, calendar: calendar)
        #expect(calendar.component(.month, from: prevMonth) == 11)
        #expect(calendar.component(.day, from: prevMonth) == 29)
    }
}
