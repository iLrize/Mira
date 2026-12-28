import Foundation
import MiraDomain
import Testing

@Suite("MiraDomain 核心契约验证")
struct MiraDomainTests {
    @Test("GameID 严格按游戏公测顺序排列且 gameBiz 映射准确")
    func gameIDReleaseOrder() {
        let expected: [GameID] = [
            .honkai2,
            .honkai3,
            .tearsOfThemis,
            .genshin,
            .starRail,
            .zzz,
            .petitPlanet,
        ]
        #expect(GameID.allCases == expected)
        #expect(GameID.zzz.gameBiz(for: .cn) == "nap_cn")
        #expect(GameID.zzz.gameBiz(for: .os) == "nap_global")
        #expect(GameID.from(gameBiz: "hkrpg_global")?.game == .starRail)
        #expect(GameID.from(gameBiz: "hkrpg_global")?.region == .os)
    }

    @Test("GameManifest 准确约束签到、补签与工作台入口")
    func gameManifestRules() {
        #expect(GameManifest.supportsCheckin(game: .honkai2, in: .cn))
        #expect(!GameManifest.supportsCheckin(game: .honkai2, in: .os))
        #expect(!GameManifest.supportsResign(game: .genshin, in: .cn))
        #expect(!GameManifest.supportsResign(game: .honkai3, in: .os))
        #expect(GameManifest.supportsResign(game: .genshin, in: .os))
        #expect(GameManifest.supportsLedger(game: .genshin, in: .cn))
        #expect(!GameManifest.supportsLedger(game: .genshin, in: .os))
        #expect(GameManifest.supportsNotes(game: .genshin, in: .os))
        #expect(!GameManifest.supportsNotes(game: .honkai3, in: .cn))
        #expect(GameManifest.availableSections(for: .genshin) == [.notes, .gacha, .ledger])
        #expect(GameManifest.gamesWithWorkspaceSections == [.genshin, .starRail, .zzz])
    }

    @Test("三款主力游戏抽卡模型保持各自独立的稀有度与池语义")
    func gachaModelsSemantics() {
        #expect(GenshinPool.from(rawGachaType: "400") == .character)
        #expect(GenshinPool.from(rawGachaType: "301") == .character)
        #expect(StarRailPool.collabCharacter.usesCollabEndpoint)
        #expect(StarRailPool.collabLightCone.usesCollabEndpoint)
        #expect(!StarRailPool.character.usesCollabEndpoint)
        #expect(ZZZRank.b.rawValue == 2)
        #expect(ZZZRank.a.rawValue == 3)
        #expect(ZZZRank.s.rawValue == 4)
        #expect(ZZZRank.b < ZZZRank.a && ZZZRank.a < ZZZRank.s)
    }

    @Test("设备指纹三态判定与补签有效剩余次数计算准确")
    func deviceFPStatusAndResignQuota() {
        let baseDevice = AccountDeviceState(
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
            deviceFP: "1234567890",
            fpUpdatedAt: nil
        )
        #expect(baseDevice.fpStatus == .unissued)

        var failedDevice = baseDevice
        failedDevice.deviceFP = "12345678901"
        #expect(failedDevice.fpStatus == .fallbackFailed)

        var issuedDevice = baseDevice
        let now = Date()
        issuedDevice.deviceFP = "38d81ef29b428"
        issuedDevice.fpUpdatedAt = now
        #expect(issuedDevice.fpStatus == .issued(now))

        let resign = ResignStatus(availableCount: 2, dailyRemaining: 1, monthlyRemaining: 3)
        #expect(resign.effectiveRemaining == 2)
        #expect(resign.canResignNow)
    }

    @Test("MiHoYoClock 固定按 Asia/Shanghai 零点判定签到日期，不受本地时区干扰")
    func shanghaiResetClock() throws {
        // UTC 2026-12-27 16:30:00 对应北京时间次日 00:30:00，必须归入 2026-12-28。
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = .gmt
        let date = try #require(
            utcCalendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 16, minute: 30, second: 0))
        )
        #expect(MiHoYoClock.shanghaiDateString(for: date) == "2026-12-28")
        #expect(MiHoYoAPILang.apiLang(for: .cn, locale: Locale(identifier: "en_US")) == "zh-cn")
        #expect(MiHoYoAPILang.apiLang(for: .os, locale: Locale(identifier: "ja_JP")) == "ja-jp")
    }

    @Test("BundledProtocolConfig 基线常量与 CN 2.121.0 / OS 4.27.0 一致")
    func bundledProtocolConfig() async {
        let config = BundledProtocolConfig()
        let cn = await config.currentBundle(for: .cn)
        let os = await config.currentBundle(for: .os)

        #expect(cn.appVersion == "2.121.0")
        #expect(cn.iosDS2Salt == "MnaPsJ3cN4HDNGHkJsTJvAbfK6DtvklZ")
        #expect(cn.h5DS2Salt == "xV8v4Qu54lUKrEYFZkJhB8cuOh9Asafs")
        #expect(os.appVersion == "4.27.0")
        #expect(os.iosDS1Salt == nil)
        #expect(await config.checkinActID(game: .genshin, region: .cn) == "e202311201442471")
        #expect(await config.checkinActID(game: .honkai2, region: .os) == nil)
    }

    @Test("AccountSession 自定义备注优先展示且空白字符自动回退默认登录标识")
    func accountSessionCustomAlias() throws {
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
            deviceFP: "38d81ef29b428",
            fpUpdatedAt: Date()
        )
        var session = AccountSession(
            regionContext: .cn,
            aid: "10086",
            mid: "mid_cn",
            displayName: "138****8000",
            credentialTier: .fullSToken,
            deviceState: device
        )
        #expect(session.effectiveDisplayName == "138****8000")

        session.customAlias = "   "
        #expect(session.effectiveDisplayName == "138****8000")

        session.customAlias = " 国服大号 "
        #expect(session.effectiveDisplayName == "国服大号")

        let encoded = try JSONEncoder().encode(session)
        let decoded = try JSONDecoder().decode(AccountSession.self, from: encoded)
        #expect(decoded.customAlias == " 国服大号 ")
        #expect(decoded.effectiveDisplayName == "国服大号")
    }
}
