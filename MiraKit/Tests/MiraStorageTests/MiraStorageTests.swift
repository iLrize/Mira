import Foundation
import MiraDomain
import MiraStorage
import Testing

@Suite("MiraStorage 持久化与 Keychain 契约验证")
struct MiraStorageTests {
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
}
