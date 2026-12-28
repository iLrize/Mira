import Foundation

/// 单游戏工作台子专题入口。
public enum GameSection: String, Sendable, Hashable, CaseIterable, Identifiable {
    case gacha
    case ledger

    public var id: String { rawValue }
}

/// 编译期游戏能力清单，借穷尽 `switch` 保证新增 `GameID` 时不漏配。
public enum GameManifest {
    public static func availableSections(for game: GameID) -> [GameSection] {
        switch game {
        case .honkai2, .honkai3, .tearsOfThemis, .petitPlanet:
            []
        case .genshin, .starRail, .zzz:
            [.gacha, .ledger]
        }
    }

    /// 资源月报（旅行者札记 / 开拓月历 / 绳网月报）当前仅对国服三款主力游戏开放。
    public static func supportsLedger(game: GameID, in region: AccountRegion) -> Bool {
        switch (game, region) {
        case (.genshin, .cn), (.starRail, .cn), (.zzz, .cn):
            true
        default:
            false
        }
    }

    /// HoYoLAB 国际服已无崩坏学园2签到活动，其余游戏双区均支持每日签到。
    public static func supportsCheckin(game: GameID, in region: AccountRegion) -> Bool {
        switch (game, region) {
        case (.honkai2, .os):
            false
        default:
            true
        }
    }

    /// 仅 OS 非崩坏3 游戏开放补签接口；CN 全系与 OS 崩3（`/event/mani`）均不支持补签。
    public static func supportsResign(game: GameID, in region: AccountRegion) -> Bool {
        switch (game, region) {
        case (_, .cn):
            false
        case (.honkai2, .os), (.honkai3, .os):
            false
        case (.tearsOfThemis, .os), (.genshin, .os), (.starRail, .os), (.zzz, .os), (.petitPlanet, .os):
            true
        }
    }
    /// 供 `游戏` Tab 渲染导航列表，自动隐藏当前版本尚无工作台页面的游戏，避免出现空壳入口。
    public static var gamesWithWorkspaceSections: [GameID] {
        GameID.allCases.filter { !availableSections(for: $0).isEmpty }
    }
}
