import Foundation
import MiraDemo
import MiraDomain
import MiraUI
import Testing

@testable import FeatureCheckin

@Suite("FeatureCheckin 批量队列与非交互风控契约验证")
struct FeatureCheckinTests {
    @Test("CN 按绑定角色展开，OS 按账号内去重游戏集合展开")
    func targetGranularityRules() async throws {
        let demo = DemoEnvironment()
        let runner = CheckinQueueRunner(
            sessionStore: demo,
            roleStore: demo,
            checkinService: demo,
            logStore: demo,
            interRequestDelayMs: 0
        )
        let items = try await runner.buildTargets()

        let cnItems = items.filter { $0.target.region == .cn }
        let osItems = items.filter { $0.target.region == .os }
        #expect(cnItems.count == 3)
        #expect(osItems.count == 2)
        #expect(cnItems.allSatisfy { $0.target.roleUID != nil })
        #expect(osItems.allSatisfy { $0.target.roleUID == nil })
    }

    @Test("后台非交互模式遇到极验风控自动记录 needs_captcha 且不中断同账号其余任务")
    func nonInteractiveBatchContinuesAfterCaptcha() async throws {
        let demo = DemoEnvironment()
        let runner = CheckinQueueRunner(
            sessionStore: demo,
            roleStore: demo,
            checkinService: demo,
            logStore: demo,
            interRequestDelayMs: 0
        )
        let items = try await runner.buildTargets()
        let summary = try await runner.runBatch(targets: items.map(\.target), interactive: false)

        // DemoEnvironment 中 CN 绝区零预设首次触发安全验证，CN 原神今日已签，其余 3 项新完成签到。
        #expect(summary.needsCaptchaCount == 1)
        #expect(summary.alreadySignedCount == 1)
        #expect(summary.succeededCount == 3)
        #expect(summary.failedCount == 0)

        let logs = try await demo.recentLogs(limit: 20)
        #expect(logs.contains { $0.game == .zzz && $0.status == .needsCaptcha })
    }

    @Test("CNMissionsAvailabilityEvaluator 在模块内部准确区分国服完整授权与降级边界")
    func cnMissionsAvailability() async throws {
        let demo = DemoEnvironment()
        let sessions = try await demo.allSessions()
        let cnFull = try #require(sessions.first { $0.region == .cn })
        let osWeb = try #require(sessions.first { $0.region == .os })

        #expect(CNMissionsAvailabilityEvaluator.evaluate(session: cnFull) == .available)
        #expect(
            CNMissionsAvailabilityEvaluator.evaluate(session: osWeb)
                == .unavailable(reason: .unsupportedRegion, canUpgradeByQR: false)
        )

        var cnWeb = cnFull
        cnWeb.credentialTier = .webCookieOnly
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

    @Test("TodayViewModel 折叠逻辑仅按今日是否已签判定，可补签项不强制占用待办列表")
    @MainActor
    func todayViewModelCollapsesSignedWithResignQuota() {
        let demo = DemoEnvironment()
        let vm = TodayViewModel(
            sessionStore: demo,
            roleStore: demo,
            checkinService: demo,
            cnMissionsService: demo,
            logStore: demo
        )
        let accountID = UUID()
        let signedWithResign = CheckinQueueItem(
            target: .osGame(accountID: accountID, game: .genshin),
            accountDisplayName: "demo",
            status: CheckinStatus(
                isSignedToday: true,
                totalSignDays: 10,
                missedDays: 2,
                resign: ResignStatus(availableCount: 3, dailyRemaining: 1, monthlyRemaining: 3)
            ),
            runState: .succeeded(totalSignDays: 10)
        )
        let unsignedItem = CheckinQueueItem(
            target: .osGame(accountID: accountID, game: .starRail),
            accountDisplayName: "demo",
            status: CheckinStatus(isSignedToday: false, totalSignDays: 5),
            runState: .idle
        )
        vm.items = [signedWithResign, unsignedItem]

        #expect(vm.activePendingItems.count == 1)
        #expect(vm.activePendingItems.first?.target.game == .starRail)
        #expect(vm.collapsibleSignedItems.count == 1)
        #expect(vm.collapsibleSignedItems.first?.target.game == .genshin)
        #expect(vm.collapsibleResignableCount == 1)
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

    @Test("开启 skipLocallySignedToday 时当日已有本地成功日志的目标直接跳过网络探测")
    func skipLocallySignedTodaySkipsRedundantNetworkCalls() async throws {
        let demo = DemoEnvironment()
        let runner = CheckinQueueRunner(
            sessionStore: demo,
            roleStore: demo,
            checkinService: demo,
            logStore: demo,
            interRequestDelayMs: 0
        )
        let items = try await runner.buildTargets()
        // 第一轮执行写入当日日志（其中 4 项成功/已签，1 项 needs_captcha）。
        let first = try await runner.runBatch(targets: items.map(\.target), interactive: false)
        #expect(first.succeededCount + first.alreadySignedCount == 4)
        #expect(first.needsCaptchaCount == 1)

        // 第二轮开启 skipLocallySignedToday：已签 4 项应全部被本地跳过计入 alreadySigned，仅剩 1 项需验证进入网络。
        let second = try await runner.runBatch(
            targets: items.map(\.target),
            interactive: false,
            skipLocallySignedToday: true
        )
        #expect(second.alreadySignedCount == 4)
        #expect(second.succeededCount == 0)
        #expect(second.needsCaptchaCount == 1)
    }

    @Test("TodayViewModel 补签失败后恢复原行状态，不永久卡在 .running")
    @MainActor
    func resignFailureRestoresPreviousRunState() async {
        final class FailingResignService: CheckinServing, Sendable {
            func fetchStatus(target: CheckinTarget, timeoutSeconds: TimeInterval?) async throws -> CheckinStatus {
                CheckinStatus(
                    isSignedToday: true,
                    totalSignDays: 10,
                    missedDays: 2,
                    resign: ResignStatus(availableCount: 2, dailyRemaining: 1, monthlyRemaining: 2)
                )
            }

            func performCheckin(
                target: CheckinTarget, interactive: Bool, timeoutSeconds: TimeInterval?
            ) async throws -> CheckinResult {
                CheckinResult(alreadySigned: true, totalSignDays: 10)
            }

            func performResign(target: CheckinTarget) async throws -> CheckinResult {
                throw MiraError.networkUnavailable
            }
        }

        let demo = DemoEnvironment()
        let vm = TodayViewModel(
            sessionStore: demo,
            roleStore: demo,
            checkinService: FailingResignService(),
            cnMissionsService: demo,
            logStore: demo
        )
        let target = CheckinTarget.osGame(accountID: UUID(), game: .genshin)
        let item = CheckinQueueItem(
            target: target,
            accountDisplayName: "Global",
            status: CheckinStatus(
                isSignedToday: true,
                totalSignDays: 10,
                missedDays: 2,
                resign: ResignStatus(availableCount: 2, dailyRemaining: 1, monthlyRemaining: 2)
            ),
            runState: .succeeded(totalSignDays: 10)
        )
        vm.items = [item]

        await vm.performResign(item)
        #expect(vm.items.first?.runState == .succeeded(totalSignDays: 10))
        #expect(vm.lastError != nil)
    }

    @Test("TodayViewModel 一键签到仅执行待处理条目，不重复请求今日已签目标")
    @MainActor
    func runAllCheckinsSkipsAlreadySignedTargets() async {
        final class CountingCheckinService: CheckinServing, Sendable {
            private let lock = NSLock()
            nonisolated(unsafe) private var signedTargets: [CheckinTarget] = []

            var recordedTargets: [CheckinTarget] {
                lock.withLock { signedTargets }
            }

            func fetchStatus(target: CheckinTarget, timeoutSeconds: TimeInterval?) async throws -> CheckinStatus {
                CheckinStatus(isSignedToday: false, totalSignDays: 3)
            }

            func performCheckin(
                target: CheckinTarget, interactive: Bool, timeoutSeconds: TimeInterval?
            ) async throws -> CheckinResult {
                lock.withLock { signedTargets.append(target) }
                return CheckinResult(alreadySigned: false, totalSignDays: 4)
            }

            func performResign(target: CheckinTarget) async throws -> CheckinResult {
                CheckinResult(alreadySigned: false, totalSignDays: 4)
            }
        }

        let service = CountingCheckinService()
        let demo = DemoEnvironment()
        let vm = TodayViewModel(
            sessionStore: demo,
            roleStore: demo,
            checkinService: service,
            cnMissionsService: demo,
            logStore: demo
        )
        let accountID = UUID()
        let signedTarget = CheckinTarget.osGame(accountID: accountID, game: .genshin)
        let pendingTarget = CheckinTarget.osGame(accountID: accountID, game: .starRail)
        vm.items = [
            CheckinQueueItem(
                target: signedTarget,
                accountDisplayName: "Global",
                status: CheckinStatus(isSignedToday: true, totalSignDays: 10),
                runState: .succeeded(totalSignDays: 10)
            ),
            CheckinQueueItem(
                target: pendingTarget,
                accountDisplayName: "Global",
                status: CheckinStatus(isSignedToday: false, totalSignDays: 3),
                runState: .idle
            ),
        ]

        await vm.runAllCheckins()
        #expect(service.recordedTargets == [pendingTarget])
    }
}
