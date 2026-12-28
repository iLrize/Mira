import Foundation
import MiraDomain
import MiraStorage
import Testing

@Suite("MiraStorage 持久化与 Keychain 契约验证")
struct MiraStorageTests {
    @Test("三款游戏抽卡表独立存储、按数值长度精确排序且 INSERT OR IGNORE 幂等去重")
    func gachaTablesIsolationAndOrdering() async throws {
        let db = try MiraDatabase.inMemory()
        let genshinStore = GRDBGenshinGachaStore(database: db)
        let starRailStore = GRDBStarRailGachaStore(database: db)
        let zzzStore = GRDBZZZGachaStore(database: db)

        // 验证 "9" 排在 "10" 之前（防止纯字典序把 "9" 误判为大于 "10"）。
        let giRecords = [
            GenshinGachaRecord(
                uid: "100000001",
                recordID: "10",
                rawGachaType: "400",
                pool: .character,
                itemID: "10000089",
                name: "芙宁娜",
                itemType: "角色",
                rarity: .fiveStar,
                time: "2026-12-10 20:00:01",
                lang: "zh-cn"
            ),
            GenshinGachaRecord(
                uid: "100000001",
                recordID: "9",
                rawGachaType: "301",
                pool: .character,
                itemID: "10000042",
                name: "刻晴",
                itemType: "角色",
                rarity: .fiveStar,
                time: "2026-12-10 20:00:00",
                lang: "zh-cn"
            ),
        ]
        let firstInserted = try await genshinStore.insertRecords(giRecords)
        let duplicateInserted = try await genshinStore.insertRecords(giRecords)
        #expect(firstInserted == 2)
        #expect(duplicateInserted == 0)
        #expect(try await genshinStore.latestRecordID(uid: "100000001", pool: .character) == "10")

        let fetchedGI = try await genshinStore.fetchRecords(uid: "100000001", pool: .character)
        #expect(fetchedGI.map(\.recordID) == ["9", "10"])
        #expect(fetchedGI[1].rawGachaType == "400")

        // 验证星铁联动池 21 独立读取。
        let hsrInserted = try await starRailStore.insertRecords([
            StarRailGachaRecord(
                uid: "100000001",
                recordID: "1733832900000000001",
                gachaID: "2050",
                pool: .collabCharacter,
                itemID: "1401",
                name: "联动角色",
                itemType: "角色",
                rarity: .fiveStar,
                time: "2026-12-11 10:00:00",
                lang: "zh-cn"
            )
        ])
        #expect(hsrInserted == 1)
        #expect(try await starRailStore.fetchRecords(uid: "100000001", pool: .collabCharacter).count == 1)
        #expect(try await starRailStore.fetchRecords(uid: "100000001", pool: .character).isEmpty)

        // 验证绝区零 rank_type = 4 (S 级) 完整往返，不与原神/星铁混表。
        let zzzInserted = try await zzzStore.insertRecords([
            ZZZGachaRecord(
                uid: "100000001",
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
        ])
        #expect(zzzInserted == 1)
        let fetchedZZZ = try await zzzStore.fetchRecords(uid: "100000001", pool: .exclusive)
        #expect(fetchedZZZ.first?.rank == .s)
        #expect(fetchedZZZ.first?.rank.rawValue == 4)
    }

    @Test("移除账号仅置空 gacha_profiles.account_id，保留全部历史抽卡并在重登时自动重关联")
    func accountDetachPreservesGachaHistory() async throws {
        let db = try MiraDatabase.inMemory()
        let genshinStore = GRDBGenshinGachaStore(database: db)
        let linker = GRDBGachaProfileLinker(database: db)

        let oldAccountID = UUID()
        let newAccountID = UUID()
        try await genshinStore.upsertProfile(
            GachaProfile(
                game: .genshin,
                uid: "100000088",
                accountID: oldAccountID,
                regionCode: "cn_gf01",
                regionTimeZone: 8,
                nickname: "旅行者"
            )
        )
        _ = try await genshinStore.insertRecords([
            GenshinGachaRecord(
                uid: "100000088",
                recordID: "100",
                rawGachaType: "301",
                pool: .character,
                itemID: "10000089",
                name: "芙宁娜",
                itemType: "角色",
                rarity: .fiveStar,
                time: "2026-12-10 20:00:00",
                lang: "zh-cn"
            )
        ])

        try await linker.detachAccount(accountID: oldAccountID)
        let detachedProfiles = try await genshinStore.profiles()
        #expect(detachedProfiles.first?.accountID == nil)
        #expect(try await genshinStore.fetchAllRecords(uid: "100000088").count == 1)

        let role = GameRole(
            accountID: newAccountID,
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "100000088",
            nickname: "旅行者",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        try await linker.relinkAccount(accountID: newAccountID, roles: [role])
        let relinkedProfiles = try await genshinStore.profiles()
        #expect(relinkedProfiles.first?.accountID == newAccountID)
    }

    @Test("SharedKeychainStore 按账号分键持久化、支持缓存失效重读及 iCloud Keychain 同步迁移")
    func keychainPerAccountIsolationAndMigration() async throws {
        let backend = InMemoryKeychainBackend()
        let store = SharedKeychainStore(backend: backend, syncPolicy: .localOnly)

        let device = AccountDeviceState(
            templateID: UUID(),
            platform: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore",
            porteDeviceID: "00000000-0000-0000-0000-000000000001",
            bbsDeviceID: "00000000-0000-0000-0000-000000000001",
            seedID: "abcdef1234567",
            seedTime: "1766880000000",
            deviceFP: "38d818dc80f91"
        )
        let cnSession = AccountSession(
            regionContext: .cn,
            aid: "10001",
            mid: "mid_1",
            displayName: "138****8000",
            credentialTier: .fullSToken,
            stoken: "v2_test_stoken",
            deviceState: device,
            sortOrder: 0
        )
        let osSession = AccountSession(
            regionContext: .os(passportRegion: .us),
            aid: "20002",
            mid: "mid_2",
            displayName: "u***@example.com",
            credentialTier: .webCookieOnly,
            deviceState: device,
            sortOrder: 1
        )

        try await store.upsert(cnSession)
        try await store.upsert(osSession)
        #expect(try await store.allSessions().count == 2)
        #expect(try await store.session(region: .os, aid: "20002")?.regionContext == .os(passportRegion: .us))

        // 验证迁移至 iCloud Keychain 后数据完整且旧 localOnly 分区已清理。
        try await store.migrateSyncPolicy(to: .iCloudKeychain)
        await store.invalidateCache()
        #expect(try await store.allSessions().count == 2)
        #expect(
            try backend.loadAll(accountPrefix: SharedKeychainStore.sessionKeyPrefix, syncPolicy: .localOnly).isEmpty
        )
        #expect(
            try backend.loadAll(accountPrefix: SharedKeychainStore.sessionKeyPrefix, syncPolicy: .iCloudKeychain).count
                == 2
        )
    }

    @Test("签到日志与角色缓存按账号正确读写与清理")
    func checkinLogsAndRoleCache() async throws {
        let db = try MiraDatabase.inMemory()
        let logStore = GRDBCheckinLogStore(database: db)
        let roleStore = GRDBRoleCacheStore(database: db)
        let accountID = UUID()

        try await logStore.insert(
            CheckinLog(
                accountID: accountID,
                game: .genshin,
                roleUID: "100000001",
                roleNickname: "旅行者",
                actionType: .sign,
                status: .needsCaptcha,
                errorCode: MiraError.captchaRequiredInBackground.diagnosticCode,
                executedAt: Date()
            )
        )
        #expect(try await logStore.recentLogs(limit: 10).first?.status == .needsCaptcha)

        let role = GameRole(
            accountID: accountID,
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "100000001",
            nickname: "旅行者",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        try await roleStore.replaceRoles(accountID: accountID, roles: [role])
        #expect(try await roleStore.roles(accountID: accountID).count == 1)

        try await logStore.deleteLogs(accountID: accountID)
        try await roleStore.deleteRoles(accountID: accountID)
        #expect(try await logStore.recentLogs(limit: 10).isEmpty)
        #expect(try await roleStore.roles(accountID: accountID).isEmpty)
    }

    @Test("FileNoteSnapshotCache 多任务并发写入不互相覆盖丢失快照")
    func fileNoteSnapshotCacheConcurrentWritesDoNotLoseData() async {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "mira_notes_test_\(UUID().uuidString)",
            isDirectory: true
        )
        let fileURL = tempDir.appendingPathComponent("cache.json")
        let cache = FileNoteSnapshotCache(customFileURL: fileURL)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let accountID = UUID()
        await withTaskGroup(of: Void.self) { group in
            for idx in 1...8 {
                group.addTask {
                    let snapshot = GameNoteSnapshot.genshin(
                        GenshinNoteSnapshot(
                            accountID: accountID,
                            region: .cn,
                            roleUID: "10000000\(idx)",
                            roleNickname: "Role\(idx)",
                            currentResin: 100 + idx,
                            resinRecoverySeconds: 3_600
                        )
                    )
                    cache.save(snapshot)
                }
            }
        }

        let loaded = cache.loadAll()
        #expect(loaded.count == 8)
        for idx in 1...8 {
            #expect(loaded[GameNoteSnapshot.cacheKey(game: .genshin, uid: "10000000\(idx)")] != nil)
        }
    }
}
