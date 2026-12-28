import Foundation
import MiraDomain

struct DemoSeedSnapshot: Sendable {
    let sessions: [UUID: AccountSession]
    let templates: [DeviceTemplate]
    let rolesByAccount: [UUID: [GameRole]]
    let checkinStatuses: [CheckinTarget: CheckinStatus]
    let checkinLogs: [CheckinLog]
    let cnMissionSummary: CNMissionSummary
    let gachaProfiles: [String: GachaProfile]
    let genshinRecords: [String: [GenshinGachaRecord]]
    let starRailRecords: [String: [StarRailGachaRecord]]
    let zzzRecords: [String: [ZZZGachaRecord]]
    let simulatedCaptchaPendingKeys: Set<CheckinTarget>
}

/// 演示模式脱敏样本数据构造器。
enum DemoSeedData {
    static func makeInitialSnapshot() -> DemoSeedSnapshot {
        let iosTemplateID = UUID(uuidString: "D1000000-0000-4000-8000-000000000001") ?? UUID()
        let androidTemplateID = UUID(uuidString: "D1000000-0000-4000-8000-000000000002") ?? UUID()
        let cnAccountID = UUID(uuidString: "D2000000-0000-4000-8000-000000000001") ?? UUID()
        let osAccountID = UUID(uuidString: "D2000000-0000-4000-8000-000000000002") ?? UUID()

        let iosTemplate = DeviceTemplate(
            id: iosTemplateID,
            name: "Default iOS Device",
            platform: .ios,
            isPreset: true,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore"
        )
        let androidTemplate = DeviceTemplate(
            id: androidTemplateID,
            name: "Default Android Device",
            platform: .android,
            isPreset: true,
            deviceName: "Pixel 9 Pro",
            deviceModel: "Pixel 9 Pro",
            sysVersion: "15",
            channel: "miyoushe"
        )

        let cnDevice = AccountDeviceState(
            templateID: iosTemplateID,
            platform: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore",
            porteDeviceID: "00000000-demo-4000-8000-000000000001",
            bbsDeviceID: "00000000-demo-4000-8000-000000000001",
            seedID: "38d818dc80f91a",
            seedTime: "1766880000000",
            deviceFP: "38d818dc80f91",
            fpUpdatedAt: Date()
        )
        let osDevice = AccountDeviceState(
            templateID: iosTemplateID,
            platform: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore",
            porteDeviceID: "00000000-demo-4000-8000-000000000002",
            bbsDeviceID: "00000000-demo-4000-8000-000000000002",
            seedID: "49e929ed91a02b",
            seedTime: "1766880000000",
            deviceFP: "49e929ed91a02",
            fpUpdatedAt: Date()
        )

        // 覆盖 1 个国服完整授权账号与 1 个国际服网页授权账号，完整展示正常功能与服务降级态。
        let cnSession = AccountSession(
            id: cnAccountID,
            regionContext: .cn,
            aid: "10086001",
            mid: "demo_cn_mid_hy",
            displayName: "138****8000",
            credentialTier: .fullSToken,
            stoken: "v2_demo_stoken",
            ltokenV2: "v2_demo_ltoken",
            cookieTokenV2: "v2_demo_cookie",
            cookieTokenUpdatedAt: Date(),
            ltokenUpdatedAt: Date(),
            deviceState: cnDevice,
            sortOrder: 0
        )
        let osSession = AccountSession(
            id: osAccountID,
            regionContext: .os(passportRegion: .sg),
            aid: "80086002",
            mid: "demo_os_mid_hy",
            displayName: "traveler***@example.com",
            credentialTier: .webCookieOnly,
            ltokenV2: "v2_demo_os_ltoken",
            cookieTokenV2: "v2_demo_os_cookie",
            cookieTokenUpdatedAt: Date(),
            ltokenUpdatedAt: Date(),
            deviceState: osDevice,
            sortOrder: 1
        )

        let cnGI = GameRole(
            accountID: cnAccountID,
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: String(localized: .demoServerCelestia),
            uid: "100000101",
            nickname: String(localized: .demoRoleTraveler),
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let cnHSR = GameRole(
            accountID: cnAccountID,
            accountRegion: .cn,
            game: .starRail,
            gameBiz: "hkrpg_cn",
            regionCode: "prod_gf_cn",
            regionName: String(localized: .demoServerAstralExpress),
            uid: "100000202",
            nickname: String(localized: .demoRoleTrailblazer),
            level: 70,
            isChosen: true,
            isOfficial: true
        )
        let cnZZZ = GameRole(
            accountID: cnAccountID,
            accountRegion: .cn,
            game: .zzz,
            gameBiz: "nap_cn",
            regionCode: "prod_gf_cn",
            regionName: String(localized: .demoServerNewEridu),
            uid: "100000303",
            nickname: String(localized: .demoRoleProxy),
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let osGI = GameRole(
            accountID: osAccountID,
            accountRegion: .os,
            game: .genshin,
            gameBiz: "hk4e_global",
            regionCode: "os_asia",
            regionName: "Asia",
            uid: "800000404",
            nickname: "Traveler",
            level: 58,
            isChosen: true,
            isOfficial: true
        )
        let osHSR = GameRole(
            accountID: osAccountID,
            accountRegion: .os,
            game: .starRail,
            gameBiz: "hkrpg_global",
            regionCode: "prod_official_asia",
            regionName: "Asia",
            uid: "800000505",
            nickname: "Trailblazer",
            level: 68,
            isChosen: true,
            isOfficial: true
        )

        let targetCNGI = CheckinTarget.cnRole(accountID: cnAccountID, role: cnGI)
        let targetCNZZZ = CheckinTarget.cnRole(accountID: cnAccountID, role: cnZZZ)
        let targetOSHSR = CheckinTarget.osGame(accountID: osAccountID, game: .starRail)
        let targetOSGI = CheckinTarget.osGame(accountID: osAccountID, game: .genshin)

        let checkinStatuses: [CheckinTarget: CheckinStatus] = [
            targetCNGI: CheckinStatus(
                isSignedToday: true,
                totalSignDays: 18,
                missedDays: 0,
                serverDate: MiHoYoClock.shanghaiDateString()
            ),
            targetCNZZZ: CheckinStatus(
                isSignedToday: false,
                totalSignDays: 14,
                missedDays: 2,
                serverDate: MiHoYoClock.shanghaiDateString()
            ),
            targetOSHSR: CheckinStatus(
                isSignedToday: false,
                totalSignDays: 15,
                missedDays: 2,
                serverDate: nil,
                resign: ResignStatus(availableCount: 3, dailyRemaining: 1, monthlyRemaining: 3)
            ),
            targetOSGI: CheckinStatus(
                isSignedToday: false,
                totalSignDays: 20,
                missedDays: 0,
                serverDate: nil
            ),
        ]

        let gachaProfiles: [String: GachaProfile] = [
            "hk4e:\(cnGI.uid)": GachaProfile(
                game: .genshin,
                uid: cnGI.uid,
                accountID: cnAccountID,
                regionCode: cnGI.regionCode,
                regionTimeZone: 8,
                nickname: cnGI.nickname,
                lastSyncedAt: Date()
            ),
            "hkrpg:\(cnHSR.uid)": GachaProfile(
                game: .starRail,
                uid: cnHSR.uid,
                accountID: cnAccountID,
                regionCode: cnHSR.regionCode,
                regionTimeZone: 8,
                nickname: cnHSR.nickname,
                lastSyncedAt: Date()
            ),
            "zzz:\(cnZZZ.uid)": GachaProfile(
                game: .zzz,
                uid: cnZZZ.uid,
                accountID: cnAccountID,
                regionCode: cnZZZ.regionCode,
                regionTimeZone: 8,
                nickname: cnZZZ.nickname,
                lastSyncedAt: Date()
            ),
        ]

        return DemoSeedSnapshot(
            sessions: [cnAccountID: cnSession, osAccountID: osSession],
            templates: [iosTemplate, androidTemplate],
            rolesByAccount: [
                cnAccountID: [cnGI, cnHSR, cnZZZ],
                osAccountID: [osGI, osHSR],
            ],
            checkinStatuses: checkinStatuses,
            checkinLogs: [
                CheckinLog(
                    accountID: cnAccountID,
                    game: .genshin,
                    roleUID: cnGI.uid,
                    roleNickname: cnGI.nickname,
                    actionType: .sign,
                    status: .succeeded,
                    executedAt: Date().addingTimeInterval(-3_600)
                )
            ],
            cnMissionSummary: CNMissionSummary(
                totalPoints: 4_850,
                todayTotalPoints: 260,
                alreadyReceivedPoints: 150,
                canGetPoints: 110
            ),
            gachaProfiles: gachaProfiles,
            genshinRecords: [cnGI.uid: makeDemoGenshinRecords(uid: cnGI.uid)],
            starRailRecords: [cnHSR.uid: makeDemoStarRailRecords(uid: cnHSR.uid)],
            zzzRecords: [cnZZZ.uid: makeDemoZZZRecords(uid: cnZZZ.uid)],
            simulatedCaptchaPendingKeys: [targetCNZZZ]
        )
    }

    private static func makeDemoGenshinRecords(uid: String) -> [GenshinGachaRecord] {
        var list: [GenshinGachaRecord] = []
        var seq: Int64 = 1_730_000_000_000_000_001

        func appendPulls(
            count: Int,
            fiveStarName: String?,
            rawType: String = "301",
            date: String
        ) {
            for index in 1...count {
                let isFiveStar = index == count && fiveStarName != nil
                let isFourStar = !isFiveStar && index % 10 == 0
                let rarity: GenshinRarity = isFiveStar ? .fiveStar : (isFourStar ? .fourStar : .threeStar)
                let name =
                    isFiveStar
                    ? (fiveStarName ?? String(localized: .demoGachaFurina))
                    : (isFourStar ? String(localized: .demoGachaXingqiu) : String(localized: .demoGachaHarbinger))
                let itemType =
                    isFiveStar || isFourStar
                    ? String(localized: .demoGachaTypeCharacter)
                    : String(localized: .demoGachaTypeWeapon)
                list.append(
                    GenshinGachaRecord(
                        uid: uid,
                        recordID: String(seq),
                        rawGachaType: rawType,
                        pool: .character,
                        itemID: isFiveStar ? "10000089" : "10000025",
                        name: name,
                        itemType: itemType,
                        rarity: rarity,
                        time: date,
                        lang: String(localized: .demoGachaLang)
                    )
                )
                seq += 1
            }
        }

        appendPulls(
            count: 64, fiveStarName: String(localized: .demoGachaXilonen), rawType: "301", date: "2026-10-15 19:20:00")
        appendPulls(
            count: 78, fiveStarName: String(localized: .demoGachaKeqing), rawType: "400", date: "2026-11-28 21:05:00")
        appendPulls(
            count: 24, fiveStarName: String(localized: .demoGachaFurina), rawType: "301", date: "2026-12-10 20:15:00")
        // 末尾垫 68 抽且未出金，直观展示距离软保底 74 抽的读数。
        appendPulls(count: 68, fiveStarName: nil, rawType: "301", date: "2026-12-26 18:00:00")
        return list
    }

    private static func makeDemoStarRailRecords(uid: String) -> [StarRailGachaRecord] {
        var list: [StarRailGachaRecord] = []
        var seq: Int64 = 1_731_000_000_000_000_001
        let lang = String(localized: .demoGachaLang)

        for index in 1...76 {
            let isFive = index == 76
            let isFour = !isFive && index % 10 == 0
            list.append(
                StarRailGachaRecord(
                    uid: uid,
                    recordID: String(seq),
                    gachaID: "2040",
                    pool: .character,
                    itemID: isFive ? "1309" : "1001",
                    name: isFive
                        ? String(localized: .demoGachaRobin)
                        : (isFour ? String(localized: .demoGachaTingyun) : String(localized: .demoGachaAdversarial)),
                    itemType: isFive || isFour
                        ? String(localized: .demoGachaTypeCharacter)
                        : String(localized: .demoGachaTypeLightCone),
                    rarity: isFive ? .fiveStar : (isFour ? .fourStar : .threeStar),
                    time: "2026-11-20 14:30:00",
                    lang: lang
                )
            )
            seq += 1
        }
        for index in 1...52 {
            let isFive = index == 52
            list.append(
                StarRailGachaRecord(
                    uid: uid,
                    recordID: String(seq),
                    gachaID: "2042",
                    pool: .character,
                    itemID: isFive ? "1101" : "1001",
                    name: isFive ? String(localized: .demoGachaBronya) : String(localized: .demoGachaAdversarial),
                    itemType: isFive
                        ? String(localized: .demoGachaTypeCharacter)
                        : String(localized: .demoGachaTypeLightCone),
                    rarity: isFive ? .fiveStar : .threeStar,
                    time: "2026-12-18 16:00:00",
                    lang: lang
                )
            )
            seq += 1
        }
        return list
    }

    private static func makeDemoZZZRecords(uid: String) -> [ZZZGachaRecord] {
        var list: [ZZZGachaRecord] = []
        var seq: Int64 = 1_732_000_000_000_000_001
        let lang = String(localized: .demoGachaLang)

        for index in 1...75 {
            let isS = index == 75
            let isA = !isS && index % 10 == 0
            list.append(
                ZZZGachaRecord(
                    uid: uid,
                    recordID: String(seq),
                    gachaID: "3008",
                    pool: .exclusive,
                    itemID: isS ? "1091" : "1011",
                    name: isS
                        ? String(localized: .demoGachaMiyabi)
                        : (isA ? String(localized: .demoGachaSoukaku) : String(localized: .demoGachaLunarPleniluna)),
                    itemType: isS || isA
                        ? String(localized: .demoGachaTypeAgent)
                        : String(localized: .demoGachaTypeWEngine),
                    rank: isS ? .s : (isA ? .a : .b),
                    time: "2026-12-12 20:00:00",
                    lang: lang
                )
            )
            seq += 1
        }
        for index in 1...40 {
            let isS = index == 40
            list.append(
                ZZZGachaRecord(
                    uid: uid,
                    recordID: String(seq),
                    gachaID: "5001",
                    pool: .bangboo,
                    itemID: isS ? "54001" : "53001",
                    name: isS ? String(localized: .demoGachaPlugboo) : String(localized: .demoGachaBagboo),
                    itemType: String(localized: .demoGachaTypeBangboo),
                    rank: isS ? .s : .a,
                    time: "2026-12-20 11:00:00",
                    lang: lang
                )
            )
            seq += 1
        }
        return list
    }
}
