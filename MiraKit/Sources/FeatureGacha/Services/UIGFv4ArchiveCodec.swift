import Foundation
import MiraDomain

public nonisolated struct GachaArchiveBundle: Sendable {
    public nonisolated struct GameSlice<Record: Sendable>: Sendable {
        public let profile: GachaProfile
        public let records: [Record]

        public init(profile: GachaProfile, records: [Record]) {
            self.profile = profile
            self.records = records
        }
    }

    public var genshin: [GameSlice<GenshinGachaRecord>]
    public var starRail: [GameSlice<StarRailGachaRecord>]
    public var zzz: [GameSlice<ZZZGachaRecord>]

    public init(
        genshin: [GameSlice<GenshinGachaRecord>] = [],
        starRail: [GameSlice<StarRailGachaRecord>] = [],
        zzz: [GameSlice<ZZZGachaRecord>] = []
    ) {
        self.genshin = genshin
        self.starRail = starRail
        self.zzz = zzz
    }
}

/// UIGF v4.1 编解码器（只读兼容旧版 UIGF v2/v3 与 SRGF v1.0）；大文件编解码标 `@concurrent` 避免阻塞主线程。
public nonisolated enum UIGFv4ArchiveCodec {
    @concurrent
    public static func encodeV4(_ bundle: GachaArchiveBundle, appVersion: String = "1.0.0") async throws -> Data {
        let hk4eNodes = bundle.genshin.map { slice in
            UIGFv4HK4EProfile(
                uid: slice.profile.uid,
                timezone: slice.profile.regionTimeZone,
                lang: slice.records.first?.lang ?? "zh-cn",
                list: slice.records.map { record in
                    UIGFv4HK4EItem(
                        uigfGachaType: record.pool.rawValue,
                        gachaType: record.rawGachaType,
                        itemID: record.itemID,
                        count: String(record.count),
                        time: record.time,
                        name: record.name,
                        itemType: record.itemType,
                        rankType: String(record.rarity.rawValue),
                        id: record.recordID
                    )
                }
            )
        }

        let hkrpgNodes = bundle.starRail.map { slice in
            UIGFv4HKRPGProfile(
                uid: slice.profile.uid,
                timezone: slice.profile.regionTimeZone,
                lang: slice.records.first?.lang ?? "zh-cn",
                list: slice.records.map { record in
                    UIGFv4HKRPGItem(
                        gachaID: record.gachaID,
                        gachaType: record.pool.rawValue,
                        itemID: record.itemID,
                        count: String(record.count),
                        time: record.time,
                        name: record.name,
                        itemType: record.itemType,
                        rankType: String(record.rarity.rawValue),
                        id: record.recordID
                    )
                }
            )
        }

        let napNodes = bundle.zzz.map { slice in
            UIGFv4NAPProfile(
                uid: slice.profile.uid,
                timezone: slice.profile.regionTimeZone,
                lang: slice.records.first?.lang ?? "zh-cn",
                list: slice.records.map { record in
                    UIGFv4NAPItem(
                        gachaID: record.gachaID,
                        gachaType: record.pool.rawValue,
                        itemID: record.itemID,
                        count: String(record.count),
                        time: record.time,
                        name: record.name,
                        itemType: record.itemType,
                        rankType: String(record.rank.rawValue),
                        id: record.recordID
                    )
                }
            )
        }

        let document = UIGFv4Document(
            info: UIGFv4Info(
                exportTimestamp: Int(Date().timeIntervalSince1970),
                exportApp: "Mira",
                exportAppVersion: appVersion,
                version: "v4.1"
            ),
            hk4e: hk4eNodes.isEmpty ? nil : hk4eNodes,
            hkrpg: hkrpgNodes.isEmpty ? nil : hkrpgNodes,
            nap: napNodes.isEmpty ? nil : napNodes
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document)
    }

    @concurrent
    public static func decode(_ data: Data) async throws -> GachaArchiveBundle {
        let decoder = JSONDecoder()

        if let v4 = try? decoder.decode(UIGFv4Document.self, from: data),
            v4.info.version.hasPrefix("v4")
        {
            return convertV4(v4)
        }

        if let srgf = try? decoder.decode(LegacySRGFDocument.self, from: data),
            srgf.info.srgfVersion != nil
        {
            return convertLegacySRGF(srgf)
        }

        if let legacyUIGF = try? decoder.decode(LegacyUIGFDocument.self, from: data),
            legacyUIGF.info.uigfVersion != nil
        {
            return convertLegacyUIGF(legacyUIGF)
        }

        throw MiraError.unsupportedArchiveFormat
    }

    private static func convertV4(_ doc: UIGFv4Document) -> GachaArchiveBundle {
        let genshinSlices: [GachaArchiveBundle.GameSlice<GenshinGachaRecord>] = (doc.hk4e ?? []).map { node in
            let lang = node.lang ?? "zh-cn"
            let profile = GachaProfile(
                game: .genshin,
                uid: node.uid.stringValue,
                regionCode: inferRegionCode(game: .genshin, uid: node.uid.stringValue),
                regionTimeZone: node.timezone
            )
            let records = node.list.compactMap { item -> GenshinGachaRecord? in
                guard let pool = GenshinPool.from(rawGachaType: item.uigfGachaType ?? item.gachaType),
                    let rankVal = Int(item.rankType ?? "3"),
                    let rarity = GenshinRarity(rawValue: rankVal)
                else {
                    return nil
                }
                return GenshinGachaRecord(
                    uid: node.uid.stringValue,
                    recordID: item.id,
                    rawGachaType: item.gachaType,
                    pool: pool,
                    itemID: item.itemID ?? "",
                    name: item.name ?? "",
                    itemType: item.itemType ?? "",
                    rarity: rarity,
                    count: Int(item.count ?? "1") ?? 1,
                    time: item.time,
                    lang: lang
                )
            }
            return GachaArchiveBundle.GameSlice(profile: profile, records: records)
        }

        let starRailSlices: [GachaArchiveBundle.GameSlice<StarRailGachaRecord>] = (doc.hkrpg ?? []).map { node in
            let lang = node.lang ?? "zh-cn"
            let profile = GachaProfile(
                game: .starRail,
                uid: node.uid.stringValue,
                regionCode: inferRegionCode(game: .starRail, uid: node.uid.stringValue),
                regionTimeZone: node.timezone
            )
            let records = node.list.compactMap { item -> StarRailGachaRecord? in
                guard let pool = StarRailPool(rawValue: item.gachaType),
                    let rankVal = Int(item.rankType ?? "3"),
                    let rarity = StarRailRarity(rawValue: rankVal)
                else {
                    return nil
                }
                return StarRailGachaRecord(
                    uid: node.uid.stringValue,
                    recordID: item.id,
                    gachaID: item.gachaID ?? "",
                    pool: pool,
                    itemID: item.itemID ?? "",
                    name: item.name ?? "",
                    itemType: item.itemType ?? "",
                    rarity: rarity,
                    count: Int(item.count ?? "1") ?? 1,
                    time: item.time,
                    lang: lang
                )
            }
            return GachaArchiveBundle.GameSlice(profile: profile, records: records)
        }

        let zzzSlices: [GachaArchiveBundle.GameSlice<ZZZGachaRecord>] = (doc.nap ?? []).map { node in
            let lang = node.lang ?? "zh-cn"
            let profile = GachaProfile(
                game: .zzz,
                uid: node.uid.stringValue,
                regionCode: inferRegionCode(game: .zzz, uid: node.uid.stringValue),
                regionTimeZone: node.timezone
            )
            let records = node.list.compactMap { item -> ZZZGachaRecord? in
                guard let pool = ZZZPool(rawValue: item.gachaType),
                    let rankVal = Int(item.rankType ?? "2"),
                    let rank = ZZZRank(rawValue: rankVal)
                else {
                    return nil
                }
                return ZZZGachaRecord(
                    uid: node.uid.stringValue,
                    recordID: item.id,
                    gachaID: item.gachaID ?? "",
                    pool: pool,
                    itemID: item.itemID ?? "",
                    name: item.name ?? "",
                    itemType: item.itemType ?? "",
                    rank: rank,
                    count: Int(item.count ?? "1") ?? 1,
                    time: item.time,
                    lang: lang
                )
            }
            return GachaArchiveBundle.GameSlice(profile: profile, records: records)
        }

        return GachaArchiveBundle(genshin: genshinSlices, starRail: starRailSlices, zzz: zzzSlices)
    }

    private static func convertLegacyUIGF(_ doc: LegacyUIGFDocument) -> GachaArchiveBundle {
        let uid = doc.info.uid
        let lang = doc.info.lang ?? "zh-cn"
        let tz = doc.info.regionTimeZone ?? 8
        let profile = GachaProfile(
            game: .genshin,
            uid: uid,
            regionCode: inferRegionCode(game: .genshin, uid: uid),
            regionTimeZone: tz
        )
        let records = doc.list.compactMap { item -> GenshinGachaRecord? in
            guard let pool = GenshinPool.from(rawGachaType: item.uigfGachaType ?? item.gachaType),
                let rankVal = Int(item.rankType ?? "3"),
                let rarity = GenshinRarity(rawValue: rankVal)
            else {
                return nil
            }
            return GenshinGachaRecord(
                uid: uid,
                recordID: item.id,
                rawGachaType: item.gachaType,
                pool: pool,
                itemID: item.itemID ?? "",
                name: item.name ?? "",
                itemType: item.itemType ?? "",
                rarity: rarity,
                count: Int(item.count ?? "1") ?? 1,
                time: item.time,
                lang: lang
            )
        }
        return GachaArchiveBundle(genshin: [GachaArchiveBundle.GameSlice(profile: profile, records: records)])
    }

    private static func convertLegacySRGF(_ doc: LegacySRGFDocument) -> GachaArchiveBundle {
        let uid = doc.info.uid
        let lang = doc.info.lang ?? "zh-cn"
        let tz = doc.info.regionTimeZone ?? 8
        let profile = GachaProfile(
            game: .starRail,
            uid: uid,
            regionCode: inferRegionCode(game: .starRail, uid: uid),
            regionTimeZone: tz
        )
        let records = doc.list.compactMap { item -> StarRailGachaRecord? in
            guard let pool = StarRailPool(rawValue: item.gachaType),
                let rankVal = Int(item.rankType ?? "3"),
                let rarity = StarRailRarity(rawValue: rankVal)
            else {
                return nil
            }
            return StarRailGachaRecord(
                uid: uid,
                recordID: item.id,
                gachaID: item.gachaID ?? "",
                pool: pool,
                itemID: item.itemID ?? "",
                name: item.name ?? "",
                itemType: item.itemType ?? "",
                rarity: rarity,
                count: Int(item.count ?? "1") ?? 1,
                time: item.time,
                lang: lang
            )
        }
        return GachaArchiveBundle(starRail: [GachaArchiveBundle.GameSlice(profile: profile, records: records)])
    }

    /// 按 UID 前缀推断离线导入档案的区服代码。
    private static func inferRegionCode(game: GameID, uid: String) -> String {
        switch game {
        case .genshin:
            if uid.hasPrefix("18") { return "os_asia" }
            switch uid.first {
            case "1", "2", "3": return "cn_gf01"
            case "5": return "cn_qd01"
            case "6": return "os_usa"
            case "7": return "os_euro"
            case "8": return "os_asia"
            case "9": return "os_cht"
            default: return ""
            }
        case .starRail:
            switch uid.first {
            case "1", "2": return "prod_gf_cn"
            case "5": return "prod_qd_cn"
            case "6": return "prod_official_usa"
            case "7": return "prod_official_eur"
            case "8": return "prod_official_asia"
            case "9": return "prod_official_cht"
            default: return ""
            }
        case .zzz:
            if uid.hasPrefix("10") { return "prod_gf_us" }
            if uid.hasPrefix("13") { return "prod_gf_jp" }
            if uid.hasPrefix("15") { return "prod_gf_eu" }
            if uid.hasPrefix("17") { return "prod_gf_sg" }
            if uid.count <= 9, !uid.isEmpty { return "prod_gf_cn" }
            return ""
        default:
            return ""
        }
    }
}
