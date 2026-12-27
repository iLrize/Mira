import Foundation

/// 原神卡池枚举（`hk4e`）；`400` 角色活动祈愿-2 与 `301` 共享保底，归入 `.character`。
public enum GenshinPool: String, Sendable, Codable, CaseIterable, Hashable {
    case character = "301"
    case weapon = "302"
    case chronicled = "500"
    case standard = "200"
    case novice = "100"

    /// 将 `400` 归并至 `.character`（原值保留于记录用于无损 UIGF 导出）。
    public static func from(rawGachaType: String) -> GenshinPool? {
        if rawGachaType == "400" {
            return .character
        }
        return GenshinPool(rawValue: rawGachaType)
    }
}

public enum GenshinRarity: Int, Sendable, Codable, Comparable, Hashable {
    case threeStar = 3
    case fourStar = 4
    case fiveStar = 5

    public static func < (lhs: GenshinRarity, rhs: GenshinRarity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// 原神抽卡记录，对应 `hk4e_gacha_items` 与 UIGF v4 `hk4e`（无 `gacha_id`）。
public struct GenshinGachaRecord: Sendable, Codable, Identifiable, Hashable {
    public var id: String { recordID }
    public let uid: String
    /// 官方 19 位递增数字串，用于排序与增量早停去重。
    public let recordID: String
    public let rawGachaType: String
    public let pool: GenshinPool
    public let itemID: String
    public let name: String
    public let itemType: String
    public let rarity: GenshinRarity
    public let count: Int
    /// 保留服务器时区原文 `"YYYY-MM-DD HH:MM:SS"`，确保 UIGF 导出字节级无损。
    public let time: String
    public let lang: String

    public init(
        uid: String,
        recordID: String,
        rawGachaType: String,
        pool: GenshinPool,
        itemID: String,
        name: String,
        itemType: String,
        rarity: GenshinRarity,
        count: Int = 1,
        time: String,
        lang: String
    ) {
        self.uid = uid
        self.recordID = recordID
        self.rawGachaType = rawGachaType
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

public protocol GenshinGachaStoring: Sendable {
    func profiles() async throws -> [GachaProfile]
    func upsertProfile(_ profile: GachaProfile) async throws
    func latestRecordID(uid: String, pool: GenshinPool) async throws -> String?
    func insertRecords(_ records: [GenshinGachaRecord]) async throws -> Int
    func fetchRecords(uid: String, pool: GenshinPool) async throws -> [GenshinGachaRecord]
    func fetchAllRecords(uid: String) async throws -> [GenshinGachaRecord]
    func deleteProfile(uid: String) async throws
}
