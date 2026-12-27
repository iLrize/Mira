import Foundation

/// 抽卡 UID 档案；独立于 `AccountSession` 以支持离线 UIGF 导入与删号保留历史。
public struct GachaProfile: Sendable, Codable, Hashable {
    public let game: GameID
    public let uid: String
    /// 移除通行证账号时置 `nil` 而非级联删表；重新登录同账号后按 `(game, uid)` 自动重新关联。
    public var accountID: UUID?
    public var regionCode: String
    /// 对应游戏服务器时区偏移小时数（+8 / +1 / -5），与 UIGF v4 `timezone` 字段对齐。
    public var regionTimeZone: Int
    public var nickname: String
    public var lastSyncedAt: Date?

    public init(
        game: GameID,
        uid: String,
        accountID: UUID? = nil,
        regionCode: String = "",
        regionTimeZone: Int = 8,
        nickname: String = "",
        lastSyncedAt: Date? = nil
    ) {
        self.game = game
        self.uid = uid
        self.accountID = accountID
        self.regionCode = regionCode
        self.regionTimeZone = regionTimeZone
        self.nickname = nickname
        self.lastSyncedAt = lastSyncedAt
    }

    public static func defaultTimeZoneOffset(for regionCode: String) -> Int {
        switch regionCode.lowercased() {
        case "os_euro", "prod_official_eur", "prod_gf_eu":
            1
        case "os_usa", "prod_official_usa", "prod_gf_us":
            -5
        default:
            8
        }
    }
}

public struct GachaAuthKey: Sendable, Hashable {
    public let game: GameID
    public let region: AccountRegion
    public let gameBiz: String
    public let regionCode: String
    public let authKey: String
    public let authKeyVersion: Int
    public let signType: Int
    public let lang: String

    public init(
        game: GameID,
        region: AccountRegion,
        gameBiz: String,
        regionCode: String,
        authKey: String,
        authKeyVersion: Int = 1,
        signType: Int = 2,
        lang: String = "zh-cn"
    ) {
        self.game = game
        self.region = region
        self.gameBiz = gameBiz
        self.regionCode = regionCode
        self.authKey = authKey
        self.authKeyVersion = authKeyVersion
        self.signType = signType
        self.lang = lang
    }
}

public struct GachaSyncProgress: Sendable, Equatable {
    public let poolCode: String
    public let page: Int
    public let fetchedCount: Int
    public let newlyAddedCount: Int

    public init(poolCode: String, page: Int, fetchedCount: Int, newlyAddedCount: Int) {
        self.poolCode = poolCode
        self.page = page
        self.fetchedCount = fetchedCount
        self.newlyAddedCount = newlyAddedCount
    }
}

public struct GachaSyncResult: Sendable, Equatable {
    public let totalFetched: Int
    public let newlyAdded: Int

    public init(totalFetched: Int, newlyAdded: Int) {
        self.totalFetched = totalFetched
        self.newlyAdded = newlyAdded
    }
}
