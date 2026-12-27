import Foundation

/// 绝区零卡池枚举（`nap`）；邦布频段 `5` 为 100% 定向，不存在常驻歪池机制。
public enum ZZZPool: String, Sendable, Codable, CaseIterable, Hashable {
    case exclusive = "2"
    case wEngine = "3"
    case bangboo = "5"
    case standard = "1"
}

/// 绝区零稀有度编码：`"2"` = B、`"3"` = A、`"4"` = S（与原神/星铁 3/4/5★ 不同）。
public enum ZZZRank: Int, Sendable, Codable, Comparable, Hashable {
    case b = 2
    case a = 3
    case s = 4

    public static func < (lhs: ZZZRank, rhs: ZZZRank) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// 绝区零抽卡记录，对应 `nap_gacha_items` 与 UIGF v4 `nap`（必填 `gacha_id`）。
public struct ZZZGachaRecord: Sendable, Codable, Identifiable, Hashable {
    public var id: String { recordID }
    public let uid: String
    public let recordID: String
    public let gachaID: String
    public let pool: ZZZPool
    public let itemID: String
    public let name: String
    public let itemType: String
    public let rank: ZZZRank
    public let count: Int
    public let time: String
    public let lang: String

    public init(
        uid: String,
        recordID: String,
        gachaID: String,
        pool: ZZZPool,
        itemID: String,
        name: String,
        itemType: String,
        rank: ZZZRank,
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
        self.rank = rank
        self.count = count
        self.time = time
        self.lang = lang
    }
}

public protocol ZZZGachaStoring: Sendable {
    func profiles() async throws -> [GachaProfile]
    func upsertProfile(_ profile: GachaProfile) async throws
    func latestRecordID(uid: String, pool: ZZZPool) async throws -> String?
    func insertRecords(_ records: [ZZZGachaRecord]) async throws -> Int
    func fetchRecords(uid: String, pool: ZZZPool) async throws -> [ZZZGachaRecord]
    func fetchAllRecords(uid: String) async throws -> [ZZZGachaRecord]
    func deleteProfile(uid: String) async throws
}
