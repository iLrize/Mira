import Foundation

/// 崩坏：星穹铁道卡池枚举（`hkrpg`），单独区分 3.4+ 联动池 `21`/`22`。
public enum StarRailPool: String, Sendable, Codable, CaseIterable, Hashable {
    case character = "11"
    case lightCone = "12"
    case collabCharacter = "21"
    case collabLightCone = "22"
    case standard = "1"
    case novice = "2"

    /// 联动池 `21`/`22` 必须请求独立端点 `getLdGachaLog` 且保底不与常规池共享。
    public var usesCollabEndpoint: Bool {
        self == .collabCharacter || self == .collabLightCone
    }
}

public enum StarRailRarity: Int, Sendable, Codable, Comparable, Hashable {
    case threeStar = 3
    case fourStar = 4
    case fiveStar = 5

    public static func < (lhs: StarRailRarity, rhs: StarRailRarity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// 星铁抽卡记录，对应 `hkrpg_gacha_items` 与 UIGF v4 `hkrpg`（必填 `gacha_id`）。
public struct StarRailGachaRecord: Sendable, Codable, Identifiable, Hashable {
    public var id: String { recordID }
    public let uid: String
    public let recordID: String
    public let gachaID: String
    public let pool: StarRailPool
    public let itemID: String
    public let name: String
    public let itemType: String
    public let rarity: StarRailRarity
    public let count: Int
    public let time: String
    public let lang: String

    public init(
        uid: String,
        recordID: String,
        gachaID: String,
        pool: StarRailPool,
        itemID: String,
        name: String,
        itemType: String,
        rarity: StarRailRarity,
        count: Int = 1,
        time: String,
        lang: String
    ) {
        self.uid = uid
        self.recordID = recordID
        self.gachaID = gachaID
        self.pool = pool
        self.itemID = itemID
        self.name = name
        self.itemType = itemType
        self.rarity = rarity
        self.count = count
        self.time = time
        self.lang = lang
    }
}

public protocol StarRailGachaStoring: Sendable {
    func profiles() async throws -> [GachaProfile]
    func upsertProfile(_ profile: GachaProfile) async throws
    func latestRecordID(uid: String, pool: StarRailPool) async throws -> String?
    func insertRecords(_ records: [StarRailGachaRecord]) async throws -> Int
    func fetchRecords(uid: String, pool: StarRailPool) async throws -> [StarRailGachaRecord]
    func fetchAllRecords(uid: String) async throws -> [StarRailGachaRecord]
    func deleteProfile(uid: String) async throws
}
