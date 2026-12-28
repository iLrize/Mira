import Foundation
import MiraDemo
import MiraDomain
import MiraNetwork
import Testing

@testable import FeatureNotes
@testable import MiraUI

@Suite("FeatureNotes 实时便笺协议、离线推算与演示数据契约验证")
struct FeatureNotesTests {
    @Test("原神/星铁/绝区零离线体力推算严格按恢复速率递增并截断在上限")
    func offlineRecoveryProjection() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let accountID = UUID()

        // 原神：160/200，剩余 40*480 = 19200s；过 80 分钟（4800s）应恢复 10 点 → 170。
        let genshin = GenshinNoteSnapshot(
            accountID: accountID,
            region: .cn,
            roleUID: "10001",
            roleNickname: "旅行者",
            fetchedAt: base,
            currentResin: 160,
            maxResin: 200,
            resinRecoverySeconds: 40 * 480
        )
        #expect(genshin.projectedResin(at: base) == 160)
        #expect(genshin.projectedResin(at: base.addingTimeInterval(4_800)) == 170)
        #expect(genshin.projectedResin(at: base.addingTimeInterval(25_000)) == 200)
        #expect(genshin.remainingSeconds(at: base.addingTimeInterval(25_000)) == 0)

        // 星铁：240/300，每 6 分钟（360s）1 点，过 60 分钟恢复 10 点 → 250。
        let starRail = StarRailNoteSnapshot(
            accountID: accountID,
            region: .cn,
            roleUID: "10002",
            roleNickname: "开拓者",
            fetchedAt: base,
            currentStamina: 240,
            maxStamina: 300,
            staminaRecoverySeconds: 60 * 360
        )
        #expect(starRail.projectedStamina(at: base.addingTimeInterval(3_600)) == 250)
        #expect(starRail.projectedStamina(at: base.addingTimeInterval(60 * 360)) == 300)

        // 绝区零：180/240，每 6 分钟 1 点，过 30 分钟恢复 5 点 → 185。
        let zzz = ZZZNoteSnapshot(
            accountID: accountID,
            region: .cn,
            roleUID: "10003",
            roleNickname: "绳匠",
            fetchedAt: base,
            currentEnergy: 180,
            maxEnergy: 240,
            energyRecoverySeconds: 60 * 360
        )
        #expect(zzz.projectedEnergy(at: base.addingTimeInterval(1_800)) == 185)
    }

    @Test("MiraDeepLink 准确构造与解析小组件跳转链接")
    func deepLinkRoundTrip() throws {
        let url = try #require(MiraDeepLink.notesURL(game: .starRail, uid: "100000202"))
        #expect(url.absoluteString == "mira://notes?game=hkrpg&uid=100000202")
        #expect(MiraDeepLink.parse(url) == .notes(game: .starRail, uid: "100000202"))

        let todayURL = try #require(MiraDeepLink.todayURL)
        #expect(MiraDeepLink.parse(todayURL) == .today)
    }

    @Test("CN/OS 实时便笺端点签名策略与宽容 DTO 解码对齐协议文档")
    func endpointsAndDTODecoding() throws {
        let cnGIWidget = NotesEndpoints.cnGenshinWidget()
        #expect(cnGIWidget.path == "/game_record/app/genshin/aapi/widget/v2")
        #expect(cnGIWidget.resolvedSignMode == .appDS2)
        #expect(cnGIWidget.resolvedAuthMode == .appSToken)

        let cnGIH5 = NotesEndpoints.cnGenshinDailyNote(roleUID: "10001", server: "cn_gf01")
        #expect(cnGIH5.path == "/game_record/app/genshin/api/dailyNote")
        #expect(cnGIH5.resolvedSignMode == .webDS2)
        #expect(cnGIH5.overrides.challengeGameID == "2")

        let osZZZ = NotesEndpoints.osZZZWidget(authMode: .webCookie)
        #expect(osZZZ.path == "/community/painter/api/nap_widget")
        #expect(osZZZ.resolvedSignMode == .appDS2)
        #expect(osZZZ.resolvedAuthMode == .webCookie)

        // 验证 CN 原神字符串 resin_recovery_time 与 OS 原神 V2 字符串数值均可无损解码。
        let cnGenshinJSON = """
            {"retcode":0,"message":"OK","data":{"current_resin":175,"max_resin":200,"resin_recovery_time":"12000","finished_task_num":4,"total_task_num":4,"is_extra_task_reward_received":true,"current_home_coin":1200,"max_home_coin":2400,"current_expedition_num":5,"max_expedition_num":5}}
            """
        let giEnv = try JSONDecoder().decode(APIEnvelope<CNGenshinNoteDTO>.self, from: Data(cnGenshinJSON.utf8))
        let giRole = GameRole(
            accountID: UUID(),
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "10001",
            nickname: "旅行者",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let giDomain = try #require(giEnv.data?.toDomain(role: giRole, isNative: true))
        #expect(giDomain.currentResin == 175)
        #expect(giDomain.resinRecoverySeconds == 12_000)
        #expect(giDomain.isExtraTaskRewardReceived)

        let osGenshinJSON = """
            {"retcode":0,"message":"OK","data":{"resin":{"current_val":"140","max_val":"200","recovery_time":"28800"},"home_coin":{"current_val":"900","max_val":"2400","recovery_time":"0"}}}
            """
        let osEnv = try JSONDecoder().decode(APIEnvelope<OSGenshinWidgetV2DTO>.self, from: Data(osGenshinJSON.utf8))
        let osDomain = try #require(osEnv.data?.toDomain(role: giRole))
        #expect(osDomain.currentResin == 140)
        #expect(osDomain.resinRecoverySeconds == 28_800)
        #expect(osDomain.currentHomeCoin == 900)
    }

    @Test("DemoNotesService 为三款主力游戏生成有效演示便笺快照")
    func demoNotesSnapshots() async throws {
        let service = DemoNotesService()
        let accountID = UUID()
        let device = AccountDeviceState(
            templateID: UUID(),
            platform: .ios,
            deviceName: "iPhone",
            deviceModel: "iPhone17,1",
            sysVersion: "26.0",
            channel: "appstore",
            porteDeviceID: "demo-1",
            bbsDeviceID: "demo-1",
            seedID: "seed",
            seedTime: "0",
            deviceFP: "38d818dc80f91",
            fpUpdatedAt: Date()
        )
        let session = AccountSession(
            id: accountID,
            regionContext: .cn,
            aid: "10086",
            mid: "mid",
            displayName: "demo",
            credentialTier: .fullSToken,
            deviceState: device
        )

        for game in [GameID.genshin, .starRail, .zzz] {
            let role = GameRole(
                accountID: accountID,
                accountRegion: .cn,
                game: game,
                gameBiz: game.gameBiz(for: .cn),
                regionCode: "cn_gf01",
                regionName: "官服",
                uid: "100001",
                nickname: "Demo",
                level: 60,
                isChosen: true,
                isOfficial: true
            )
            let snap = try await service.fetchNote(for: role, session: session)
            #expect(snap.game == game)
            #expect(snap.projectedPrimaryValue() > 0)
            #expect(snap.maxPrimaryValue >= 200)
        }
    }

    @Test("NoteDisplayPolicy 支持跨账号自定义排序、隐藏过滤与新增角色追加")
    func noteDisplayPreferencesOrderingAndHiding() {
        let acc1 = UUID()
        let acc2 = UUID()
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
            deviceFP: "38d818dc80f91"
        )
        let sessions = [
            AccountSession(
                id: acc1,
                regionContext: .cn,
                aid: "1",
                mid: "m1",
                displayName: "acc1",
                credentialTier: .fullSToken,
                deviceState: device
            ),
            AccountSession(
                id: acc2,
                regionContext: .os(passportRegion: .sg),
                aid: "2",
                mid: "m2",
                displayName: "acc2",
                credentialTier: .fullSToken,
                deviceState: device
            ),
        ]
        let gi1 = GameRole(
            accountID: acc1,
            accountRegion: .cn,
            game: .genshin,
            gameBiz: "hk4e_cn",
            regionCode: "cn_gf01",
            regionName: "天空岛",
            uid: "1001",
            nickname: "旅",
            level: 60,
            isChosen: true,
            isOfficial: true
        )
        let sr1 = GameRole(
            accountID: acc1,
            accountRegion: .cn,
            game: .starRail,
            gameBiz: "hkrpg_cn",
            regionCode: "prod_gf_cn",
            regionName: "星穹列车",
            uid: "2001",
            nickname: "开",
            level: 70,
            isChosen: true,
            isOfficial: true
        )
        let zzz1 = GameRole(
            accountID: acc1,
            accountRegion: .cn,
            game: .zzz,
            gameBiz: "nap_cn",
            regionCode: "prod_gf_cn",
            regionName: "新艾利都",
            uid: "3001",
            nickname: "绳1",
            level: 50,
            isChosen: true,
            isOfficial: true
        )
        let zzz2 = GameRole(
            accountID: acc2,
            accountRegion: .os,
            game: .zzz,
            gameBiz: "nap_global",
            regionCode: "prod_gf_jp",
            regionName: "Asia",
            uid: "3002",
            nickname: "绳2",
            level: 45,
            isChosen: true,
            isOfficial: true
        )

        let roles = [gi1, sr1, zzz1, zzz2]
        // 期望顺序：绝区零1号 -> 原神 -> 绝区零2号，隐藏崩铁。
        let orderedKeys = [
            GameNoteSnapshot.cacheKey(game: .zzz, uid: "3001"),
            GameNoteSnapshot.cacheKey(game: .genshin, uid: "1001"),
            GameNoteSnapshot.cacheKey(game: .zzz, uid: "3002"),
        ]
        let hiddenKeys: Set<String> = [GameNoteSnapshot.cacheKey(game: .starRail, uid: "2001")]
        let policy = NoteDisplayPolicy(orderedRoleKeys: orderedKeys, hiddenRoleKeys: hiddenKeys)

        let visible = policy.apply(to: roles, sessions: sessions, includeHidden: false)
        #expect(visible.map(\.uid) == ["3001", "1001", "3002"])

        let all = policy.apply(to: roles, sessions: sessions, includeHidden: true)
        #expect(all.map(\.uid) == ["3001", "1001", "3002", "2001"])
    }

    @Test("StaminaNotificationScheduler 纯计算函数精准处理提前量、回退至满额与已满跳过")
    func staminaNotificationPlanCalculation() throws {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let accountID = UUID()

        // 还有 3 小时回满：选「满额前 1 小时」应在 +2 小时触发。
        let threeHoursLeft = GameNoteSnapshot.genshin(
            GenshinNoteSnapshot(
                accountID: accountID,
                region: .cn,
                roleUID: "10001",
                roleNickname: "旅行者",
                fetchedAt: base,
                currentResin: 178,
                maxResin: 200,
                resinRecoverySeconds: 3 * 3_600
            )
        )
        let leadPlan = try #require(
            StaminaNotificationScheduler.computePlan(
                for: threeHoursLeft,
                leadOption: .oneHourBefore,
                now: base
            )
        )
        #expect(Int(leadPlan.fireDate.timeIntervalSince(base)) == 2 * 3_600)
        #expect(
            leadPlan.title
                == String(
                    localized: .staminaAlertTitleUpcoming(
                        DomainDisplayFormatter.compactGameName(.genshin),
                        DomainDisplayFormatter.notePrimaryResourceName(for: .genshin)
                    )
                )
        )

        // 仅剩 30 分钟回满：选「满额前 1 小时」时提前点已过，自动回退到满额时刻触发。
        let halfHourLeft = GameNoteSnapshot.zzz(
            ZZZNoteSnapshot(
                accountID: accountID,
                region: .cn,
                roleUID: "30001",
                roleNickname: "绳匠",
                fetchedAt: base,
                currentEnergy: 235,
                maxEnergy: 240,
                energyRecoverySeconds: 1_800
            )
        )
        let fallbackPlan = try #require(
            StaminaNotificationScheduler.computePlan(
                for: halfHourLeft,
                leadOption: .oneHourBefore,
                now: base
            )
        )
        #expect(Int(fallbackPlan.fireDate.timeIntervalSince(base)) == 1_800)
        #expect(
            fallbackPlan.title
                == String(
                    localized: .staminaAlertTitleFull(
                        DomainDisplayFormatter.compactGameName(.zzz),
                        DomainDisplayFormatter.notePrimaryResourceName(for: .zzz)
                    )
                )
        )

        // 已回满的快照不生成重复通知。
        let alreadyFull = GameNoteSnapshot.starRail(
            StarRailNoteSnapshot(
                accountID: accountID,
                region: .cn,
                roleUID: "20001",
                roleNickname: "开拓者",
                fetchedAt: base,
                currentStamina: 300,
                maxStamina: 300,
                staminaRecoverySeconds: 0
            )
        )
        #expect(
            StaminaNotificationScheduler.computePlan(
                for: alreadyFull,
                leadOption: .atFull,
                now: base
            ) == nil
        )
    }

    @Test("模块级 String Catalog 强类型符号支持完整中英本地化与英文位置参数重排")
    func bilingualLocalizationBundleIntegrity() throws {
        var gameEn = LocalizedStringResource.gameGenshin
        gameEn.locale = Locale(identifier: "en")
        #expect(String(localized: gameEn) == "Genshin Impact")

        var gameZh = LocalizedStringResource.gameGenshin
        gameZh.locale = Locale(identifier: "zh-Hans")
        #expect(String(localized: gameZh) == "原神")

        var noteEn = LocalizedStringResource.notesTitle
        noteEn.locale = Locale(identifier: "en")
        #expect(String(localized: noteEn) == "Real-Time Notes")

        // 验证包含重排位置占位符的英文模板（%1$@ / %2$lld / %3$lld）通过强类型符号无崩溃格式化。
        var staminaEn = LocalizedStringResource.staminaAlertBodyUpcoming("Original Resin", 2, 200)
        staminaEn.locale = Locale(identifier: "en")
        #expect(String(localized: staminaEn) == "Original Resin will reach cap (200) in about 2h.")

        var staminaZh = LocalizedStringResource.staminaAlertBodyUpcoming("原粹树脂", 2, 200)
        staminaZh.locale = Locale(identifier: "zh-Hans")
        #expect(String(localized: staminaZh) == "原粹树脂将在约 2 小时后达到上限（200）。")
    }

    @Test("NotesWorkspaceViewModel 在账号移除后清理已删角色的内存快照与当前上下文")
    @MainActor
    func notesViewModelPrunesRemovedAccountSnapshots() async throws {
        let demo = DemoEnvironment()
        let cache = InMemoryNoteSnapshotCache()
        let prefs = InMemoryPreferencesStore()
        let vm = NotesWorkspaceViewModel(
            sessionStore: demo,
            roleStore: demo,
            notesService: DemoNotesService(),
            snapshotCache: cache,
            preferencesStore: prefs,
            enablesSystemIntegrations: false
        )

        let sessions = try await demo.allSessions()
        let roles = try await demo.allRoles()
        await vm.applyWorkspaceSnapshot(sessions: sessions, roles: roles, forceRefresh: true)
        #expect(!vm.snapshotsByKey.isEmpty)
        let firstRole = try #require(vm.allNoteRoles.first)
        vm.preselectContext(game: firstRole.game, role: firstRole)
        #expect(vm.activeRole != nil)

        // 模拟移除全部账号：内存快照、错误映射与 activeRole 必须同步清零。
        await vm.applyWorkspaceSnapshot(sessions: [], roles: [], forceRefresh: true)
        #expect(vm.snapshotsByKey.isEmpty)
        #expect(vm.allNoteRoles.isEmpty)
        #expect(vm.noteRoles.isEmpty)
        #expect(vm.activeRole == nil)
        #expect(vm.activeSession == nil)
    }
}
