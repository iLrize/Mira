import Foundation

/// 按公测时间排序的游戏标识；原始值对齐 `x-rpc-signgame`（绝区零 `gameBiz` 为 `nap_*`）。
public enum GameID: String, Sendable, Codable, CaseIterable, Hashable, Identifiable {
    case honkai2 = "bh2"
    case honkai3 = "bh3"
    case tearsOfThemis = "nxx"
    case genshin = "hk4e"
    case starRail = "hkrpg"
    case zzz = "zzz"
    case petitPlanet = "hyg"

    public var id: String { rawValue }

    public func gameBiz(for region: AccountRegion) -> String {
        switch (self, region) {
        case (.honkai2, .cn): "bh2_cn"
        case (.honkai2, .os): "bh2_global"
        case (.honkai3, .cn): "bh3_cn"
        case (.honkai3, .os): "bh3_global"
        case (.tearsOfThemis, .cn): "nxx_cn"
        case (.tearsOfThemis, .os): "nxx_global"
        case (.genshin, .cn): "hk4e_cn"
        case (.genshin, .os): "hk4e_global"
        case (.starRail, .cn): "hkrpg_cn"
        case (.starRail, .os): "hkrpg_global"
        case (.zzz, .cn): "nap_cn"
        case (.zzz, .os): "nap_global"
        case (.petitPlanet, .cn): "hyg_cn"
        case (.petitPlanet, .os): "hyg_global"
        }
    }

    public static func from(gameBiz: String) -> (game: GameID, region: AccountRegion)? {
        let normalized = gameBiz.lowercased()
        for game in GameID.allCases {
            for region in AccountRegion.allCases where game.gameBiz(for: region) == normalized {
                return (game, region)
            }
        }
        return nil
    }
}

/// 通行证下绑定的游戏角色缓存实体。
/// 同一 OS 账号可在多个区服（如亚服、美服）拥有同款游戏角色，因此主键包含 `regionCode` 与 `uid`。
public struct GameRole: Sendable, Codable, Identifiable, Hashable {
    public var id: String { "\(game.rawValue):\(regionCode):\(uid)" }
    public let accountID: UUID
    public let accountRegion: AccountRegion
    public let game: GameID
    public let gameBiz: String
    public let regionCode: String
    public let regionName: String
    public let uid: String
    public var nickname: String
    public var level: Int
    public var isChosen: Bool
    public var isOfficial: Bool

    public init(
        accountID: UUID,
        accountRegion: AccountRegion,
        game: GameID,
        gameBiz: String,
        regionCode: String,
        regionName: String,
        uid: String,
        nickname: String,
        level: Int,
        isChosen: Bool,
        isOfficial: Bool
    ) {
        self.accountID = accountID
        self.accountRegion = accountRegion
        self.game = game
        self.gameBiz = gameBiz
        self.regionCode = regionCode
        self.regionName = regionName
        self.uid = uid
        self.nickname = nickname
        self.level = level
        self.isChosen = isChosen
        self.isOfficial = isOfficial
    }
}
