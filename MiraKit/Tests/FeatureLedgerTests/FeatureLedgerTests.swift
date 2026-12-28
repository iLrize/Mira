import Foundation
import MiraDemo
import MiraDomain
import MiraNetwork
import Synchronization
import Testing

@testable import FeatureLedger
@testable import MiraUI

private final class StubLedgerTransport: HTTPTransporting, Sendable {
    typealias Handler = @Sendable (URL, HTTPMethod, [String: String]) async throws -> RawHTTPResponse

    private struct State: Sendable {
        var capturedURLs: [URL] = []
        var capturedHeaders: [[String: String]] = []
    }

    private let state = Mutex(State())
    private let handler: Handler

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    var capturedURLs: [URL] { state.withLock { $0.capturedURLs } }
    var capturedHeaders: [[String: String]] { state.withLock { $0.capturedHeaders } }

    func send(
        url: URL,
        method: HTTPMethod,
        headers: [String: String],
        body: Data?,
        timeout: TimeInterval
    ) async throws -> RawHTTPResponse {
        state.withLock { current in
            current.capturedURLs.append(url)
            current.capturedHeaders.append(headers)
        }
        return try await handler(url, method, headers)
    }
}

private actor StubSessionStore: SessionStoring {
    private var sessions: [UUID: AccountSession]

    init(sessions: [AccountSession]) {
        self.sessions = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
    }

    func allSessions() async throws -> [AccountSession] { Array(sessions.values) }
    func session(id: UUID) async throws -> AccountSession? { sessions[id] }
    func session(region: AccountRegion, aid: String) async throws -> AccountSession? {
        sessions.values.first { $0.region == region && $0.aid == aid }
    }
    func upsert(_ session: AccountSession) async throws { sessions[session.id] = session }
    func deleteSession(id: UUID) async throws { sessions.removeValue(forKey: id) }
}

@Suite("FeatureLedger 资源月报可用性、协议解码与演示数据源验证")
struct FeatureLedgerTests {
    @Test("LedgerAvailabilityEvaluator 严格区分国服可用、国际服不可用与未绑定状态")
    func availabilityRules() {
        let accountID = UUID()
        let cnGenshin = GameRole(
            accountID: accountID,
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "100000101",
            nickname: "旅行者",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let osGenshin = GameRole(
            accountID: accountID,
            accountRegion: .os,
            game: .genshin,
            gameBiz: "hk4e_global",
            regionCode: "os_asia",
            regionName: "Asia",
            uid: "800000101",
            nickname: "Traveler",
            level: 58,
            isChosen: true,
            isOfficial: true
        )

        #expect(LedgerAvailabilityEvaluator.evaluate(game: .genshin, role: cnGenshin) == .available)
        #expect(
            LedgerAvailabilityEvaluator.evaluate(game: .genshin, role: osGenshin)
                == .unavailable(reason: .osRegionUnsupported, canUpgradeByQR: false)
        )
        #expect(
            LedgerAvailabilityEvaluator.evaluate(game: .genshin, role: nil)
                == .unavailable(reason: .noBoundRole, canUpgradeByQR: false)
        )
        #expect(
            LedgerAvailabilityEvaluator.evaluate(game: .honkai3, role: cnGenshin)
                == .unavailable(reason: .unsupportedGame, canUpgradeByQR: false)
        )
    }

    @Test("LedgerMonthSummary 月份文案与等效抽数换算准确")
    func summaryFormattingAndEstimatedPulls() {
        let summary = LedgerMonthSummary(
            game: .genshin,
            uid: "10001",
            regionCode: "cn_gf01",
            currentMonth: "12",
            optionalMonths: ["10", "11", "12"],
            primaryAmount: 11_420,
            secondaryAmount: 4_820_000,
            categories: []
        )
        #expect(summary.estimatedPulls == 71)
        #expect(DomainDisplayFormatter.ledgerMonthLabel("12") == String(localized: .ledgerMonthNumber(12)))
        #expect(
            DomainDisplayFormatter.ledgerMonthLabel("202612") == String(localized: .ledgerMonthYearMonth("2026", 12)))
        #expect(DomainDisplayFormatter.ledgerSectionTitle(for: .genshin) == String(localized: .ledgerSectionGenshin))
        #expect(DomainDisplayFormatter.ledgerSectionTitle(for: .starRail) == String(localized: .ledgerSectionStarRail))
        #expect(DomainDisplayFormatter.ledgerSectionTitle(for: .zzz) == String(localized: .ledgerSectionZzz))

        // 上月为 0 时避免显示 +111900%，改为净增量文案；上月极小基数导致超 999% 时收敛为 +999%+。
        let zeroLast = LedgerMonthSummary(
            game: .genshin,
            uid: "10001",
            regionCode: "cn_gf01",
            currentMonth: "12",
            optionalMonths: [],
            primaryAmount: 1_120,
            secondaryAmount: 0,
            lastMonthPrimaryAmount: 0,
            primaryRatePercent: 111_900,
            categories: []
        )
        #expect(zeroLast.monthOverMonthBadge?.deltaText == "+1,120")

        let tinyLast = LedgerMonthSummary(
            game: .genshin,
            uid: "10001",
            regionCode: "cn_gf01",
            currentMonth: "12",
            optionalMonths: [],
            primaryAmount: 10_000,
            secondaryAmount: 0,
            lastMonthPrimaryAmount: 100,
            primaryRatePercent: 9_900,
            categories: []
        )
        #expect(tinyLast.monthOverMonthBadge?.deltaText == "+999%+")

        let normalLast = LedgerMonthSummary(
            game: .genshin,
            uid: "10001",
            regionCode: "cn_gf01",
            currentMonth: "12",
            optionalMonths: [],
            primaryAmount: 12_000,
            secondaryAmount: 0,
            lastMonthPrimaryAmount: 10_000,
            primaryRatePercent: 20,
            categories: []
        )
        #expect(normalLast.monthOverMonthBadge?.deltaText == "+20%")
    }

    @Test("LedgerAPI 准确路由至三款游戏主机、绝区零携带 webDS2 与英文来源中文映射并完成防御性解码")
    func apiRoutingAndDecodingAcrossThreeGames() async throws {
        let accountID = UUID()
        let device = AccountDeviceState(
            templateID: UUID(),
            platform: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore",
            porteDeviceID: "00000000-0000-4000-8000-000000000001",
            bbsDeviceID: "00000000-0000-4000-8000-000000000001",
            seedID: "38d818dc80f91a",
            seedTime: "1766880000000",
            deviceFP: "38d818dc80f91"
        )
        let session = AccountSession(
            id: accountID,
            regionContext: .cn,
            aid: "10086001",
            mid: "cn_mid_01",
            displayName: "138****8000",
            credentialTier: .webCookieOnly,
            ltokenV2: "ltoken_demo",
            cookieTokenV2: "cookie_demo",
            deviceState: device
        )

        let transport = StubLedgerTransport { url, _, _ in
            let body: String
            switch url.path {
            case "/event/ys_ledger/monthInfo":
                body = """
                    {"retcode":0,"message":"OK","data":{"uid":100000101,"region":"cn_gf01","data_month":12,"optional_month":[10,11,12],"day_data":{"current_primogems":160,"current_mora":90000},"month_data":{"current_primogems":11200,"current_mora":4200000,"last_primogems":9600,"primogems_rate":17,"group_by":[{"action_id":1,"action":"每日委托","num":1800,"percent":16}]}}}
                    """
            case "/event/srledger/month_info":
                body = """
                    {"retcode":0,"message":"OK","data":{"uid":"100000202","region":"prod_gf_cn","data_month":"202612","optional_month":["202611","202612"],"day_data":{"current_hcoin":150,"current_rails_pass":1},"month_data":{"current_hcoin":12800,"current_rails_pass":14,"last_hcoin":10200,"hcoin_rate":25,"group_by":[{"action":"每日实训","num":2400,"percent":19}]}}}
                    """
            case "/event/nap_ledger/month_info":
                body = """
                    {"retcode":0,"message":"OK","data":{"uid":"100000303","region":"prod_gf_cn","data_month":"202612","optional_month":["202611","202612"],"month_data":{"list":[{"data_type":"PolychromesData","data_name":"菲林","count":9600},{"data_type":"BooponsData","data_name":"邦布券","count":12}],"income_components":[{"action":"event_rewards","num":3600,"percent":38},{"action":"daily_activity_rewards","num":2400,"percent":25}]}}}
                    """
            default:
                body = """
                    {"retcode":0,"message":"OK","data":{"list":[{"action_id":1,"name":"每日委托","time":"2026-12-28 08:00:00","num":60}]}}
                    """
            }
            return RawHTTPResponse(statusCode: 200, normalizedHeaders: [:], data: Data(body.utf8))
        }

        let store = StubSessionStore(sessions: [session])
        let executor = CoreTransportExecutor(
            transport: transport,
            sessionStore: store,
            configProvider: BundledProtocolConfig()
        )
        let pipeline = RequestPipeline(
            executor: executor,
            refreshCoordinator: SessionRefreshCoordinator(sessionStore: store, executor: executor),
            sessionStore: store
        )
        let api = LedgerAPI(pipeline: pipeline)

        let giRole = GameRole(
            accountID: accountID,
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "100000101",
            nickname: "旅行者",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let hsrRole = GameRole(
            accountID: accountID,
            accountRegion: .cn,
            game: .starRail,
            gameBiz: "hkrpg_cn",
            regionCode: "prod_gf_cn",
            regionName: "星穹列车",
            uid: "100000202",
            nickname: "开拓者",
            level: 70,
            isChosen: true,
            isOfficial: true
        )
        let zzzRole = GameRole(
            accountID: accountID,
            accountRegion: .cn,
            game: .zzz,
            gameBiz: "nap_cn",
            regionCode: "prod_gf_cn",
            regionName: "新艾利都",
            uid: "100000303",
            nickname: "绳匠",
            level: 60,
            isChosen: true,
            isOfficial: true
        )

        let giSummary = try await api.fetchMonthSummary(role: giRole, month: nil)
        #expect(giSummary.primaryAmount == 11_200)
        #expect(giSummary.optionalMonths == ["10", "11", "12"])
        #expect(giSummary.categories.first?.actionName == "每日委托")

        let hsrSummary = try await api.fetchMonthSummary(role: hsrRole, month: "202612")
        #expect(hsrSummary.primaryAmount == 12_800)
        #expect(hsrSummary.secondaryAmount == 14)

        let zzzSummary = try await api.fetchMonthSummary(role: zzzRole, month: "202612")
        #expect(zzzSummary.primaryAmount == 9_600)
        #expect(zzzSummary.secondaryAmount == 12)
        #expect(zzzSummary.categories.first?.actionName == "event_rewards")
        #expect(LedgerCategoryFormatter.displayName(for: "event_rewards") == String(localized: .ledgerCategoryEvent))

        let detail = try await api.fetchMonthDetail(
            role: giRole,
            month: "12",
            currencyType: .primary,
            page: 1,
            pageSize: 20
        )
        #expect(detail.entries.count == 1)
        #expect(detail.entries.first?.amount == 60)
        #expect(!detail.hasMore)

        // 验证首请求走 hk4e-api.mihoyo.com，所有请求均携带 device_fp；原神/星铁免 DS，绝区零携带 webDS2 与 act.mihoyo.com 来源头。
        #expect(transport.capturedURLs.first?.host == "hk4e-api.mihoyo.com")
        #expect(transport.capturedHeaders.allSatisfy { $0["x-rpc-device_fp"] == "38d818dc80f91" })
        #expect(transport.capturedHeaders[0]["DS"] == nil)
        #expect(transport.capturedHeaders[1]["DS"] == nil)
        #expect(transport.capturedHeaders[2]["DS"] != nil)
        #expect(transport.capturedHeaders[2]["Referer"] == "https://act.mihoyo.com/")
        #expect(zzzSummary.categories.map(\.actionName) == ["event_rewards", "daily_activity_rewards"])
        #expect(
            zzzSummary.categories.map { LedgerCategoryFormatter.displayName(for: $0.actionName) }
                == [String(localized: .ledgerCategoryEvent), String(localized: .ledgerCategoryDaily)]
        )
    }

    @Test("LedgerWorkspaceViewModel 切换游戏清空旧 summary 且 summary 失败时不发起脏月份 detail 请求")
    @MainActor
    func viewModelClearsStaleSummaryAndGuardsDetailRequests() async {
        final class FailingZZZService: LedgerServing, Sendable {
            let detailCallCount = Mutex(0)

            func fetchMonthSummary(role: GameRole, month: String?) async throws -> LedgerMonthSummary {
                if role.game == .genshin {
                    return LedgerMonthSummary(
                        game: .genshin,
                        uid: role.uid,
                        regionCode: role.regionCode,
                        currentMonth: "10",
                        optionalMonths: ["10"],
                        primaryAmount: 5_000,
                        secondaryAmount: 100_000,
                        categories: []
                    )
                }
                throw MiraError.deviceFPMissing
            }

            func fetchMonthDetail(
                role: GameRole,
                month: String,
                currencyType: LedgerCurrencyType,
                page: Int,
                pageSize: Int
            ) async throws -> LedgerDetailPage {
                detailCallCount.withLock { $0 += 1 }
                return LedgerDetailPage(entries: [], hasMore: false)
            }
        }

        let service = FailingZZZService()
        let vm = LedgerWorkspaceViewModel(service: service)
        let accountID = UUID()
        let giRole = GameRole(
            accountID: accountID,
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "100000101",
            nickname: "旅行者",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let zzzRole = GameRole(
            accountID: accountID,
            accountRegion: .cn,
            game: .zzz,
            gameBiz: "nap_cn",
            regionCode: "prod_gf_cn",
            regionName: "新艾利都",
            uid: "100000303",
            nickname: "绳匠",
            level: 60,
            isChosen: true,
            isOfficial: true
        )

        await vm.syncContext(game: .genshin, role: giRole)
        #expect(vm.summary?.currentMonth == "10")

        await vm.syncContext(game: .zzz, role: zzzRole)
        #expect(vm.summary == nil)
        #expect(vm.selectedMonth.isEmpty)

        await vm.refreshCurrentMonth()
        #expect(service.detailCallCount.withLock { $0 } == 0)
    }

    @Test("DemoLedgerService 为三款国服演示角色提供完整月报与明细样本")
    func demoLedgerService() async throws {
        let demo = DemoLedgerService()
        let role = GameRole(
            accountID: UUID(),
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "100000101",
            nickname: "旅行者",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let summary = try await demo.fetchMonthSummary(role: role, month: nil)
        #expect(summary.primaryAmount > 0)
        #expect(!summary.categories.isEmpty)

        let page = try await demo.fetchMonthDetail(
            role: role,
            month: summary.currentMonth,
            currencyType: .primary,
            page: 1,
            pageSize: 20
        )
        #expect(!page.entries.isEmpty)
    }

    @Test("LedgerWorkspaceViewModel 快速切换游戏时丢弃先发后到的旧月报响应")
    @MainActor
    func staleSummaryResponseDoesNotOverwriteCurrentGame() async {
        final class DelayedGenshinLedgerService: LedgerServing, Sendable {
            func fetchMonthSummary(role: GameRole, month: String?) async throws -> LedgerMonthSummary {
                if role.game == .genshin {
                    try await Task.sleep(for: .milliseconds(120))
                    return LedgerMonthSummary(
                        game: .genshin,
                        uid: role.uid,
                        regionCode: role.regionCode,
                        currentMonth: "10",
                        optionalMonths: ["10"],
                        primaryAmount: 9_999,
                        secondaryAmount: 0,
                        categories: []
                    )
                }
                return LedgerMonthSummary(
                    game: .starRail,
                    uid: role.uid,
                    regionCode: role.regionCode,
                    currentMonth: "202612",
                    optionalMonths: ["202612"],
                    primaryAmount: 12_345,
                    secondaryAmount: 10,
                    categories: []
                )
            }

            func fetchMonthDetail(
                role: GameRole, month: String, currencyType: LedgerCurrencyType, page: Int, pageSize: Int
            ) async throws -> LedgerDetailPage {
                LedgerDetailPage(entries: [], hasMore: false)
            }
        }

        let vm = LedgerWorkspaceViewModel(service: DelayedGenshinLedgerService())
        let accountID = UUID()
        let giRole = GameRole(
            accountID: accountID, accountRegion: .cn, game: .genshin, gameBiz: "hk4e_cn",
            regionCode: "cn_gf01", regionName: "天空岛", uid: "10001", nickname: "GI",
            level: 60, isChosen: true, isOfficial: true
        )
        let srRole = GameRole(
            accountID: accountID, accountRegion: .cn, game: .starRail, gameBiz: "hkrpg_cn",
            regionCode: "prod_gf_cn", regionName: "星穹列车", uid: "20001", nickname: "SR",
            level: 70, isChosen: true, isOfficial: true
        )

        let slowTask = Task { await vm.syncContext(game: .genshin, role: giRole) }
        try? await Task.sleep(for: .milliseconds(20))
        await vm.syncContext(game: .starRail, role: srRole)
        await slowTask.value

        #expect(vm.selectedGame == .starRail)
        #expect(vm.summary?.game == .starRail)
        #expect(vm.summary?.primaryAmount == 12_345)
    }
}
