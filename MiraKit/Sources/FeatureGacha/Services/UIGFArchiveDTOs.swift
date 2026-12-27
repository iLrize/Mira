import Foundation

// MARK: - UIGF v4.1 与兼容旧版 UIGF/SRGF 归档 JSON Schema

nonisolated struct StringOrIntUID: Codable, Sendable {
    let stringValue: String

    init(_ value: String) {
        stringValue = value
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            stringValue = str
        } else if let intVal = try? container.decode(Int64.self) {
            stringValue = String(intVal)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid UID")
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(stringValue)
    }
}

nonisolated struct UIGFv4Info: Codable, Sendable {
    let exportTimestamp: Int
    let exportApp: String
    let exportAppVersion: String
    let version: String

    enum CodingKeys: String, CodingKey {
        case exportTimestamp = "export_timestamp"
        case exportApp = "export_app"
        case exportAppVersion = "export_app_version"
        case version
    }
}

nonisolated struct UIGFv4HK4EItem: Codable, Sendable {
    let uigfGachaType: String?
    let gachaType: String
    let itemID: String?
    let count: String?
    let time: String
    let name: String?
    let itemType: String?
    let rankType: String?
    let id: String

    enum CodingKeys: String, CodingKey {
        case uigfGachaType = "uigf_gacha_type"
        case gachaType = "gacha_type"
        case itemID = "item_id"
        case count
        case time
        case name
        case itemType = "item_type"
        case rankType = "rank_type"
        case id
    }
}

nonisolated struct UIGFv4HK4EProfile: Codable, Sendable {
    let uid: StringOrIntUID
    let timezone: Int
    let lang: String?
    let list: [UIGFv4HK4EItem]

    init(uid: String, timezone: Int, lang: String?, list: [UIGFv4HK4EItem]) {
        self.uid = StringOrIntUID(uid)
        self.timezone = timezone
        self.lang = lang
        self.list = list
    }
}

nonisolated struct UIGFv4HKRPGItem: Codable, Sendable {
    let gachaID: String?
    let gachaType: String
    let itemID: String?
    let count: String?
    let time: String
    let name: String?
    let itemType: String?
    let rankType: String?
    let id: String

    enum CodingKeys: String, CodingKey {
        case gachaID = "gacha_id"
        case gachaType = "gacha_type"
        case itemID = "item_id"
        case count
        case time
        case name
        case itemType = "item_type"
        case rankType = "rank_type"
        case id
    }
}

nonisolated struct UIGFv4HKRPGProfile: Codable, Sendable {
    let uid: StringOrIntUID
    let timezone: Int
    let lang: String?
    let list: [UIGFv4HKRPGItem]

    init(uid: String, timezone: Int, lang: String?, list: [UIGFv4HKRPGItem]) {
        self.uid = StringOrIntUID(uid)
        self.timezone = timezone
        self.lang = lang
        self.list = list
    }
}

nonisolated struct UIGFv4NAPItem: Codable, Sendable {
    let gachaID: String?
    let gachaType: String
    let itemID: String?
    let count: String?
    let time: String
    let name: String?
    let itemType: String?
    let rankType: String?
    let id: String

    enum CodingKeys: String, CodingKey {
        case gachaID = "gacha_id"
        case gachaType = "gacha_type"
        case itemID = "item_id"
        case count
        case time
        case name
        case itemType = "item_type"
        case rankType = "rank_type"
        case id
    }
}

nonisolated struct UIGFv4NAPProfile: Codable, Sendable {
    let uid: StringOrIntUID
    let timezone: Int
    let lang: String?
    let list: [UIGFv4NAPItem]

    init(uid: String, timezone: Int, lang: String?, list: [UIGFv4NAPItem]) {
        self.uid = StringOrIntUID(uid)
        self.timezone = timezone
        self.lang = lang
        self.list = list
    }
}

nonisolated struct UIGFv4Document: Codable, Sendable {
    let info: UIGFv4Info
    let hk4e: [UIGFv4HK4EProfile]?
    let hkrpg: [UIGFv4HKRPGProfile]?
    let nap: [UIGFv4NAPProfile]?
}

nonisolated struct LegacyUIGFDocument: Decodable, Sendable {
    nonisolated struct Info: Decodable, Sendable {
        let uid: String
        let lang: String?
        let regionTimeZone: Int?
        let uigfVersion: String?

        enum CodingKeys: String, CodingKey {
            case uid
            case lang
            case regionTimeZone = "region_time_zone"
            case uigfVersion = "uigf_version"
        }
    }

    let info: Info
    let list: [UIGFv4HK4EItem]
}

nonisolated struct LegacySRGFDocument: Decodable, Sendable {
    nonisolated struct Info: Decodable, Sendable {
        let uid: String
        let lang: String?
        let regionTimeZone: Int?
        let srgfVersion: String?

        enum CodingKeys: String, CodingKey {
            case uid
            case lang
            case regionTimeZone = "region_time_zone"
            case srgfVersion = "srgf_version"
        }
    }

    let info: Info
    let list: [UIGFv4HKRPGItem]
}
