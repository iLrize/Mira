import Foundation
import MiraDomain
import MiraNetwork
import MiraStorage
import MiraUI
import Synchronization
import Testing

@testable import FeatureGacha

private final class StubGachaHTTPTransport: HTTPTransporting, Sendable {
    typealias Handler = @Sendable (URL) async throws -> RawHTTPResponse
    private let handler: Handler

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    func send(
        url: URL,
        method: HTTPMethod,
        headers: [String: String],
        body: Data?,
        timeout: TimeInterval
    ) async throws -> RawHTTPResponse {
        try await handler(url)
    }
}

@Suite("FeatureGacha 三游戏独立保底分析、增量分页与 UIGF v4.1 编解码验证")
struct FeatureGachaTests {
    @Test("原神 400 并入 301 保底计算，集录祈愿 500 不展示跨期大保底锁")
    func genshinPityAnalysis() async {
        let catalog = BundledProtocolConfig.defaultStandardCatalog
        var records: [GenshinGachaRecord] = []
        var seq = 1

        func appendPulls(count: Int, fiveStar: String?, rawType: String) {
            for idx in 1...count {
                let isFive = idx == count && fiveStar != nil
                records.append(
                    GenshinGachaRecord(
                        uid: "10001",
                        recordID: String(seq),
                        rawGachaType: rawType,
                        pool: .character,
                        itemID: "1",
                        name: isFive ? (fiveStar ?? "") : "黎明神剑",
                        itemType: isFive ? "角色" : "武器",
                        rarity: isFive ? .fiveStar : .threeStar,
                        time: "2026-12-01 12:00:00",
                        lang: "zh-cn"
                    )
                )
                seq += 1
            }
        }

        // 75 抽歪刻晴 -> 触发大保底；25 抽必中芙宁娜（不计入小保底胜率分母）；再垫 10 抽。
        appendPulls(count: 75, fiveStar: "刻晴", rawType: "400")
        appendPulls(count: 25, fiveStar: "芙宁娜", rawType: "301")
        appendPulls(count: 10, fiveStar: nil, rawType: "301")

        let summary = await GenshinPityAnalyzer.analyze(
            pool: .character,
            orderedRecords: records,
            catalog: catalog
        )
        #expect(summary.totalPulls == 110)
        #expect(summary.currentPity == 10)
        #expect(summary.currentFourStarPity == 10)
        #expect(summary.fourStarCount == 0)
        #expect(summary.nextIsGuaranteed == false)
        #expect(summary.averageFiveStarCost == 50.0)
        #expect(summary.averageUPCost == 100.0)
        #expect(summary.minPullCost == 25)
        #expect(summary.maxPullCost == 75)
        #expect(summary.currentCycleRecords.count == 10)
        #expect(summary.upWinRate == 0.0)
        #expect(summary.fiveStarEntries.count == 2)
        #expect(summary.fiveStarEntries[0].record.name == "芙宁娜")
        #expect(summary.fiveStarEntries[1].isStandard)

        let chronicled = await GenshinPityAnalyzer.analyze(
            pool: .chronicled,
            orderedRecords: [],
            catalog: catalog
        )
        #expect(chronicled.nextIsGuaranteed == nil)
    }

    @Test("绝区零严格按 rank=4(S 级) 统计，邦布频段 5 无歪池大小保底")
    func zzzSRankAndBangbooAnalysis() async {
        let catalog = BundledProtocolConfig.defaultStandardCatalog
        let exclusiveRecords = [
            ZZZGachaRecord(
                uid: "10001",
                recordID: "1",
                gachaID: "3001",
                pool: .exclusive,
                itemID: "1",
                name: "苍角",
                itemType: "代理人",
                rank: .a,
                time: "2026-12-01 12:00:00",
                lang: "zh-cn"
            ),
            ZZZGachaRecord(
                uid: "10001",
                recordID: "2",
                gachaID: "3001",
                pool: .exclusive,
                itemID: "2",
                name: "猫又",
                itemType: "代理人",
                rank: .s,
                time: "2026-12-01 12:00:01",
                lang: "zh-cn"
            ),
        ]
        let exclusive = await ZZZPityAnalyzer.analyze(
            pool: .exclusive,
            orderedRecords: exclusiveRecords,
            catalog: catalog
        )
        #expect(exclusive.sRankEntries.count == 1)
        #expect(exclusive.sRankEntries[0].pullCost == 2)
        #expect(exclusive.sRankEntries[0].isStandard)
        #expect(exclusive.nextIsGuaranteed == true)

        let bangboo = await ZZZPityAnalyzer.analyze(
            pool: .bangboo,
            orderedRecords: [
                ZZZGachaRecord(
                    uid: "10001",
                    recordID: "10",
                    gachaID: "5001",
                    pool: .bangboo,
                    itemID: "54001",
                    name: "格莉丝布",
                    itemType: "邦布",
                    rank: .s,
                    time: "2026-12-02 12:00:00",
                    lang: "zh-cn"
                )
            ],
            catalog: catalog
        )
        #expect(bangboo.hardPity == 80)
        #expect(bangboo.softPityStart == 65)
        #expect(bangboo.nextIsGuaranteed == nil)
        #expect(bangboo.upWinRate == nil)
    }

    @Test("GachaPaginationRunner 命中本地已有最大 record_id 时增量早停且不再翻下一页")
    func paginationIncrementalEarlyStop() async throws {
        var pagesFetched = 0
        let result = try await GachaPaginationRunner.syncPool(
            poolCode: "301",
            localLatestID: "105",
            pageDelayMs: 0,
            recordID: { $0 },
            fetchPage: { endID in
                pagesFetched += 1
                if endID == "0" {
                    return ["108", "107", "106", "105", "104"]
                }
                return ["103", "102"]
            },
            persistPage: { novel in novel.count }
        )
        #expect(pagesFetched == 1)
        #expect(result.newlyAdded == 3)
    }

    @Test("UIGF v4.1 三游戏联合编解码无损往返且兼容旧版 SRGF v1.0 导入")
    func uigfV4RoundTripAndLegacySRGF() async throws {
        let original = GachaArchiveBundle(
            genshin: [
                GachaArchiveBundle.GameSlice(
                    profile: GachaProfile(game: .genshin, uid: "10001", regionTimeZone: 8),
                    records: [
                        GenshinGachaRecord(
                            uid: "10001",
                            recordID: "1733832900000000001",
                            rawGachaType: "400",
                            pool: .character,
                            itemID: "10000089",
                            name: "芙宁娜",
                            itemType: "角色",
                            rarity: .fiveStar,
                            time: "2026-12-10 20:15:00",
                            lang: "zh-cn"
                        )
                    ]
                )
            ],
            zzz: [
                GachaArchiveBundle.GameSlice(
                    profile: GachaProfile(game: .zzz, uid: "10002", regionTimeZone: 8),
                    records: [
                        ZZZGachaRecord(
                            uid: "10002",
                            recordID: "1733832900000000099",
                            gachaID: "3001",
                            pool: .exclusive,
                            itemID: "1091",
                            name: "星见雅",
                            itemType: "代理人",
                            rank: .s,
                            time: "2026-12-12 12:00:00",
                            lang: "zh-cn"
                        )
                    ]
                )
            ]
        )

        let data = try await UIGFv4ArchiveCodec.encodeV4(original)
        let decoded = try await UIGFv4ArchiveCodec.decode(data)
        #expect(decoded.genshin.first?.records.first?.rawGachaType == "400")
        #expect(decoded.genshin.first?.records.first?.pool == .character)
        #expect(decoded.zzz.first?.records.first?.rank == .s)
        #expect(decoded.zzz.first?.records.first?.rank.rawValue == 4)

        let legacySRGF = """
            {"info":{"uid":"60001","lang":"en-us","region_time_zone":-5,"srgf_version":"v1.0"},"list":[{"gacha_id":"2001","gacha_type":"11","item_id":"1309","count":"1","time":"2026-11-01 09:00:00","name":"Robin","item_type":"Character","rank_type":"5","id":"90001"}]}
            """
        let importedSRGF = try await UIGFv4ArchiveCodec.decode(Data(legacySRGF.utf8))
        #expect(importedSRGF.starRail.first?.profile.regionTimeZone == -5)
        #expect(importedSRGF.starRail.first?.records.first?.rarity == .fiveStar)
    }

    @Test("ClipboardURLDetector 准确提取 authkey 与 game_biz 所属游戏区服")
    func clipboardURLDetection() throws {
        let raw =
            "https://public-operation-hkrpg-sg.hoyoverse.com/common/gacha_record/api/getGachaLog?authkey_ver=1&sign_type=2&auth_appid=webview_gacha&game_biz=hkrpg_global&region=prod_official_asia&lang=en-us&authkey=test%2Bkey%2F1%3D%3D"
        let parsed = try #require(ClipboardURLDetector.parse(rawText: raw))
        #expect(parsed.game == .starRail)
        #expect(parsed.region == .os)
        #expect(parsed.authKey == "test+key/1==")
        #expect(parsed.regionCode == "prod_official_asia")
    }

    @Test("GachaSyncAvailabilityEvaluator 在模块内部准确判定 CN/OS 与星铁直连降级")
    func gachaSyncAvailability() {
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
        let cnWeb = AccountSession(
            regionContext: .cn,
            aid: "1001",
            mid: "mid_cn",
            displayName: "138****8000",
            credentialTier: .webCookieOnly,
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

        #expect(GachaSyncAvailabilityEvaluator.evaluate(game: .genshin, session: osWeb) == .available)
        #expect(
            GachaSyncAvailabilityEvaluator.evaluate(game: .genshin, session: cnWeb)
                == .degraded(reason: .cnWebCookieUnsupported, canUpgradeByQR: true)
        )
        #expect(
            GachaSyncAvailabilityEvaluator.evaluate(game: .starRail, session: cnWeb)
                == .degraded(reason: .cnStarRailDirectUnsupported, canUpgradeByQR: false)
        )
    }

    @Test("抽卡 authkey 中的 '+' 字符被严格 percent-encode 且绝区零 rank_type=4 正确解析为 S 级")
    func gachaQueryEncodingAndZZZRankParsing() async throws {
        let capturedURL = Mutex<String>("")
        let transport = StubGachaHTTPTransport { url in
            capturedURL.withLock { $0 = url.absoluteString }
            let json = """
                {"retcode":0,"message":"OK","data":{"list":[{"id":"1733832900000000099","uid":"10001","gacha_type":"2","gacha_id":"3001","item_id":"1091","count":"1","time":"2026-12-12 12:00:00","name":"星见雅","lang":"zh-cn","item_type":"代理人","rank_type":"4"}]}}
                """
            return RawHTTPResponse(statusCode: 200, normalizedHeaders: [:], data: Data(json.utf8))
        }
        let keychain = SharedKeychainStore(backend: InMemoryKeychainBackend())
        let executor = CoreTransportExecutor(
            transport: transport,
            sessionStore: keychain,
            configProvider: BundledProtocolConfig()
        )
        let coordinator = SessionRefreshCoordinator(sessionStore: keychain, executor: executor)
        let pipeline = RequestPipeline(executor: executor, refreshCoordinator: coordinator, sessionStore: keychain)

        let api = ZZZGachaAPI(pipeline: pipeline)
        let authKey = GachaAuthKey(
            game: .zzz,
            region: .cn,
            gameBiz: "nap_cn",
            regionCode: "prod_gf_cn",
            authKey: "abc+def/ghi=="
        )
        let records = try await api.fetchPage(authKey: authKey, pool: .exclusive, endID: "0")
        let urlString = capturedURL.withLock { $0 }

        #expect(urlString.contains("authkey=abc%2Bdef%2Fghi%3D%3D"))
        #expect(urlString.contains("real_gacha_type=2"))
        #expect(records.count == 1)
        #expect(records.first?.rank == .s)
    }

    @Test("角色切换标签正确去重避免 OS 出现 uid (uid)，并结合区服与账号备注展示")
    func profileSwitcherLabelDeduplication() throws {
        let accountID = UUID()
        let device = AccountDeviceState(
            templateID: UUID(),
            platform: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore",
            porteDeviceID: "d1",
            bbsDeviceID: "d1",
            seedID: "s1",
            seedTime: "0",
            deviceFP: "38d818dc80f91",
            fpUpdatedAt: Date()
        )
        let osSession = AccountSession(
            id: accountID,
            regionContext: .os(passportRegion: .sg),
            aid: "80001",
            mid: "mid_os",
            displayName: "user@example.com",
            customAlias: "亚服小号",
            credentialTier: .fullSToken,
            deviceState: device
        )
        let osProfileWithUIDAsName = GachaProfile(
            game: .genshin,
            uid: "800000404",
            accountID: accountID,
            regionCode: "os_asia",
            regionTimeZone: 8,
            nickname: "800000404"
        )
        let osRoleWithUIDAsName = GameRole(
            accountID: accountID,
            accountRegion: .os,
            game: .genshin,
            gameBiz: "hk4e_global",
            regionCode: "os_asia",
            regionName: "Asia",
            uid: "800000404",
            nickname: "800000404",
            level: 58,
            isChosen: true,
            isOfficial: true
        )
        let offlineProfile = GachaProfile(
            game: .genshin,
            uid: "100000101",
            accountID: nil,
            regionCode: "cn_gf01",
            regionTimeZone: 8,
            nickname: ""
        )
        let celestia = try #require(DomainDisplayFormatter.serverName(for: "cn_gf01"))

        // 验证双行切换菜单模型（主行角色名/备注，副行区服与 UID，不产生长串拼接）。
        let osItem = DomainDisplayFormatter.roleSwitcherItem(
            profile: osProfileWithUIDAsName,
            role: osRoleWithUIDAsName,
            session: osSession
        )
        #expect(osItem.title == "亚服小号")
        #expect(osItem.subtitle == "Asia · 800000404")

        let offlineItem = DomainDisplayFormatter.roleSwitcherItem(
            profile: offlineProfile,
            role: nil,
            session: nil
        )
        #expect(offlineItem.title == "UID 100000101")
        #expect(offlineItem.subtitle == celestia)
    }

    @Test("GachaSyncService 直连同步即使 0 新增也必定落盘档案并更新 lastSyncedAt")
    func directSyncAlwaysUpsertsProfileAndLastSyncedAt() async throws {
        let db = try MiraDatabase.inMemory()
        let giStore = GRDBGenshinGachaStore(database: db)
        let srStore = GRDBStarRailGachaStore(database: db)
        let zzzStore = GRDBZZZGachaStore(database: db)

        let transport = StubGachaHTTPTransport { _ in
            let body = #"{"retcode":0,"message":"OK","data":{"list":[]}}"#
            return RawHTTPResponse(statusCode: 200, normalizedHeaders: [:], data: Data(body.utf8))
        }
        let executor = CoreTransportExecutor(
            transport: transport,
            sessionStore: SharedKeychainStore(backend: InMemoryKeychainBackend()),
            configProvider: BundledProtocolConfig()
        )
        let pipeline = RequestPipeline(
            executor: executor,
            refreshCoordinator: SessionRefreshCoordinator(
                sessionStore: SharedKeychainStore(backend: InMemoryKeychainBackend()),
                executor: executor
            ),
            sessionStore: SharedKeychainStore(backend: InMemoryKeychainBackend())
        )
        let syncService = GachaSyncService(
            genshinStore: giStore,
            starRailStore: srStore,
            zzzStore: zzzStore,
            genshinAPI: GenshinGachaAPI(pipeline: pipeline)
        )
        let role = GameRole(
            accountID: UUID(),
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "100088888",
            nickname: "荧",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let authKey = GachaAuthKey(
            game: .genshin,
            region: .cn,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            authKey: "dummy_key",
            authKeyVersion: 1,
            signType: 2
        )

        try await syncService.sync(authKey: authKey, preferredRole: role) { _ in }

        let profiles = try await giStore.profiles()
        #expect(profiles.count == 1)
        #expect(profiles.first?.uid == "100088888")
        #expect(profiles.first?.nickname == "荧")
        #expect(profiles.first?.lastSyncedAt != nil)
    }

    @Test("GachaPaginationRunner 中途断网或取消不提前写库，避免下次增量早停形成永久漏抽断层")
    func paginationMidSyncFailureDoesNotPersistPartialGap() async throws {
        struct DummyItem: Sendable { let id: String }
        var persistedBatches: [[String]] = []
        var failSecondPage = true

        do {
            _ = try await GachaPaginationRunner.syncPool(
                poolCode: "301",
                localLatestID: nil,
                pageDelayMs: 0,
                recordID: \.id,
                fetchPage: { endID in
                    if endID == "0" {
                        return [DummyItem(id: "200"), DummyItem(id: "199")]
                    }
                    if failSecondPage {
                        throw MiraError.networkUnavailable
                    }
                    if endID == "199" {
                        return [DummyItem(id: "198"), DummyItem(id: "197")]
                    }
                    return []
                },
                persistPage: { batch in
                    persistedBatches.append(batch.map(\.id))
                    return batch.count
                }
            )
            Issue.record("Expected networkUnavailable on page 2")
        } catch MiraError.networkUnavailable {
            // 预期失败：第 1 页绝不能提前落盘。
        }
        #expect(persistedBatches.isEmpty)

        // 重试恢复后整池完整落盘，4 条记录连续无断层。
        failSecondPage = false
        let result = try await GachaPaginationRunner.syncPool(
            poolCode: "301",
            localLatestID: nil,
            pageDelayMs: 0,
            recordID: \.id,
            fetchPage: { endID in
                if endID == "0" {
                    return [DummyItem(id: "200"), DummyItem(id: "199")]
                }
                if endID == "199" {
                    return [DummyItem(id: "198"), DummyItem(id: "197")]
                }
                return []
            },
            persistPage: { batch in
                persistedBatches.append(batch.map(\.id))
                return batch.count
            }
        )
        #expect(result.newlyAdded == 4)
        #expect(persistedBatches == [["200", "199", "198", "197"]])
    }

    @Test("导入 UIGF 档案时保留既有绑定账号元数据，并为离线导入 UID 自动推断区服代码")
    func uigfImportMergesExistingProfileMetadataAndInfersRegion() async throws {
        let db = try MiraDatabase.inMemory()
        let giStore = GRDBGenshinGachaStore(database: db)
        let srStore = GRDBStarRailGachaStore(database: db)
        let zzzStore = GRDBZZZGachaStore(database: db)
        let archiveService = GachaArchiveService(
            genshinStore: giStore,
            starRailStore: srStore,
            zzzStore: zzzStore
        )

        let accountID = UUID()
        let syncedAt = Date(timeIntervalSince1970: 1_760_000_000)
        try await giStore.upsertProfile(
            GachaProfile(
                game: .genshin,
                uid: "100000101",
                accountID: accountID,
                regionCode: "cn_gf01",
                regionTimeZone: 8,
                nickname: "旅行者",
                lastSyncedAt: syncedAt
            )
        )

        let rawJSON = """
            {
              "info": { "export_timestamp": 1760000100, "export_app": "Test", "export_app_version": "1.0", "version": "v4.1" },
              "hk4e": [{
                "uid": "100000101",
                "timezone": 8,
                "lang": "zh-cn",
                "list": [{
                  "uigf_gacha_type": "301", "gacha_type": "301", "item_id": "10000089",
                  "count": "1", "time": "2025-05-01 12:00:00", "name": "芙宁娜",
                  "item_type": "角色", "rank_type": "5", "id": "1714500000000000001"
                }]
              }],
              "hkrpg": [{
                "uid": "800012345",
                "timezone": 8,
                "lang": "en-us",
                "list": [{
                  "gacha_id": "2001", "gacha_type": "11", "item_id": "1308",
                  "count": "1", "time": "2025-05-02 12:00:00", "name": "Acheron",
                  "item_type": "Character", "rank_type": "5", "id": "1714600000000000001"
                }]
              }]
            }
            """
        let added = try await archiveService.importArchiveData(Data(rawJSON.utf8))
        #expect(added == 2)

        let giProfile = try #require(try await giStore.profiles().first { $0.uid == "100000101" })
        #expect(giProfile.accountID == accountID)
        #expect(giProfile.nickname == "旅行者")
        #expect(giProfile.regionCode == "cn_gf01")
        #expect(giProfile.lastSyncedAt != nil)

        let srProfile = try #require(try await srStore.profiles().first { $0.uid == "800012345" })
        #expect(srProfile.regionCode == "prod_official_asia")
    }
}
