import Foundation

/// 编译期游戏能力清单，借穷尽 `switch` 保证新增 `GameID` 时不漏配。
public enum GameManifest {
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
}
