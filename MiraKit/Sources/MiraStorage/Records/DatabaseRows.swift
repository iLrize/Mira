import Foundation
import GRDB
import MiraDomain

/// GRDB 持久化行模型与领域实体映射。
struct GachaProfileRow: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "gacha_profiles"

    let gameID: String
    let uid: String
    let accountID: String?
    let regionCode: String
    let regionTimeZone: Int
    let nickname: String
    let lastSyncedAt: Double?

    enum CodingKeys: String, CodingKey {
        case gameID = "game_id"
        case uid
        case accountID = "account_id"
        case regionCode = "region_code"
        case regionTimeZone = "region_time_zone"
        case nickname
        case lastSyncedAt = "last_synced_at"
    }

    init(profile: GachaProfile) {
        gameID = profile.game.rawValue
        uid = profile.uid
        accountID = profile.accountID?.uuidString
        regionCode = profile.regionCode
        regionTimeZone = profile.regionTimeZone
        nickname = profile.nickname
        lastSyncedAt = profile.lastSyncedAt?.timeIntervalSince1970
    }

    func toDomain() -> GachaProfile? {
        guard let game = GameID(rawValue: gameID) else {
            return nil
        }
        return GachaProfile(
            game: game,
            uid: uid,
            accountID: accountID.flatMap(UUID.init(uuidString:)),
            regionCode: regionCode,
            regionTimeZone: regionTimeZone,
            nickname: nickname,
            lastSyncedAt: lastSyncedAt.map { Date(timeIntervalSince1970: $0) }
        )
    }
}

struct GenshinGachaRow: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "hk4e_gacha_items"

    let uid: String
    let recordID: String
    let rawGachaType: String
    let uigfGachaType: String
    let itemID: String
    let name: String
    let itemType: String
    let rankType: Int
    let count: Int
    let time: String
    let lang: String

    enum CodingKeys: String, CodingKey {
        case uid
        case recordID = "record_id"
        case rawGachaType = "raw_gacha_type"
        case uigfGachaType = "uigf_gacha_type"
        case itemID = "item_id"
        case name
        case itemType = "item_type"
        case rankType = "rank_type"
        case count
        case time
        case lang
    }

    init(record: GenshinGachaRecord) {
        uid = record.uid
        recordID = record.recordID
        rawGachaType = record.rawGachaType
        uigfGachaType = record.pool.rawValue
        itemID = record.itemID
        name = record.name
        itemType = record.itemType
        rankType = record.rarity.rawValue
        count = record.count
        time = record.time
        lang = record.lang
    }

    func toDomain() -> GenshinGachaRecord? {
        guard let pool = GenshinPool(rawValue: uigfGachaType),
            let rarity = GenshinRarity(rawValue: rankType)
        else {
            return nil
        }
        return GenshinGachaRecord(
            uid: uid,
            recordID: recordID,
            rawGachaType: rawGachaType,
            pool: pool,
            itemID: itemID,
            name: name,
            itemType: itemType,
            rarity: rarity,
            count: count,
            time: time,
            lang: lang
        )
    }
}

struct StarRailGachaRow: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "hkrpg_gacha_items"

    let uid: String
    let recordID: String
    let gachaID: String
    let gachaType: String
    let itemID: String
    let name: String
    let itemType: String
    let rankType: Int
    let count: Int
    let time: String
    let lang: String

    enum CodingKeys: String, CodingKey {
        case uid
        case recordID = "record_id"
        case gachaID = "gacha_id"
        case gachaType = "gacha_type"
        case itemID = "item_id"
        case name
        case itemType = "item_type"
        case rankType = "rank_type"
        case count
        case time
        case lang
    }

    init(record: StarRailGachaRecord) {
        uid = record.uid
        recordID = record.recordID
        gachaID = record.gachaID
        gachaType = record.pool.rawValue
        itemID = record.itemID
        name = record.name
        itemType = record.itemType
        rankType = record.rarity.rawValue
        count = record.count
        time = record.time
        lang = record.lang
    }

    func toDomain() -> StarRailGachaRecord? {
        guard let pool = StarRailPool(rawValue: gachaType),
            let rarity = StarRailRarity(rawValue: rankType)
        else {
            return nil
        }
        return StarRailGachaRecord(
            uid: uid,
            recordID: recordID,
            gachaID: gachaID,
            pool: pool,
            itemID: itemID,
            name: name,
            itemType: itemType,
            rarity: rarity,
            count: count,
            time: time,
            lang: lang
        )
    }
}

struct ZZZGachaRow: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "nap_gacha_items"

    let uid: String
    let recordID: String
    let gachaID: String
    let gachaType: String
    let itemID: String
    let name: String
    let itemType: String
    let rankType: Int
    let count: Int
    let time: String
    let lang: String

    enum CodingKeys: String, CodingKey {
        case uid
        case recordID = "record_id"
        case gachaID = "gacha_id"
        case gachaType = "gacha_type"
        case itemID = "item_id"
        case name
        case itemType = "item_type"
        case rankType = "rank_type"
        case count
        case time
        case lang
    }

    init(record: ZZZGachaRecord) {
        uid = record.uid
        recordID = record.recordID
        gachaID = record.gachaID
        gachaType = record.pool.rawValue
        itemID = record.itemID
        name = record.name
        itemType = record.itemType
        rankType = record.rank.rawValue
        count = record.count
        time = record.time
        lang = record.lang
    }

    func toDomain() -> ZZZGachaRecord? {
        guard let pool = ZZZPool(rawValue: gachaType),
            let rank = ZZZRank(rawValue: rankType)
        else {
            return nil
        }
        return ZZZGachaRecord(
            uid: uid,
            recordID: recordID,
            gachaID: gachaID,
            pool: pool,
            itemID: itemID,
            name: name,
            itemType: itemType,
            rank: rank,
            count: count,
            time: time,
            lang: lang
        )
    }
}

struct CheckinLogRow: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "checkin_logs"

    let id: String
    let accountID: String
    let gameID: String
    let roleUID: String?
    let roleNickname: String?
    let actionType: String
    let status: String
    let errorCode: String?
    let serverRetcode: Int?
    let rawServerMessage: String?
    let executedAt: Double

    enum CodingKeys: String, CodingKey {
        case id
        case accountID = "account_id"
        case gameID = "game_id"
        case roleUID = "role_uid"
        case roleNickname = "role_nickname"
        case actionType = "action_type"
        case status
        case errorCode = "error_code"
        case serverRetcode = "server_retcode"
        case rawServerMessage = "raw_server_message"
        case executedAt = "executed_at"
    }

    init(log: CheckinLog) {
        id = log.id.uuidString
        accountID = log.accountID.uuidString
        gameID = log.game.rawValue
        roleUID = log.roleUID
        roleNickname = log.roleNickname
        actionType = log.actionType.rawValue
        status = log.status.rawValue
        errorCode = log.errorCode
        serverRetcode = log.serverRetcode
        rawServerMessage = log.rawServerMessage
        executedAt = log.executedAt.timeIntervalSince1970
    }

    func toDomain() -> CheckinLog? {
        guard let uuid = UUID(uuidString: id),
            let accountUUID = UUID(uuidString: accountID),
            let game = GameID(rawValue: gameID),
            let action = CheckinActionType(rawValue: actionType),
            let logStatus = CheckinLogStatus(rawValue: status)
        else {
            return nil
        }
        return CheckinLog(
            id: uuid,
            accountID: accountUUID,
            game: game,
            roleUID: roleUID,
            roleNickname: roleNickname,
            actionType: action,
            status: logStatus,
            errorCode: errorCode,
            serverRetcode: serverRetcode,
            rawServerMessage: rawServerMessage,
            executedAt: Date(timeIntervalSince1970: executedAt)
        )
    }
}

struct GameRoleRow: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "cached_game_roles"

    let accountID: String
    let accountRegion: String
    let gameID: String
    let gameBiz: String
    let regionCode: String
    let regionName: String
    let uid: String
    let nickname: String
    let level: Int
    let isChosen: Int
    let isOfficial: Int
    let updatedAt: Double

    enum CodingKeys: String, CodingKey {
        case accountID = "account_id"
        case accountRegion = "account_region"
        case gameID = "game_id"
        case gameBiz = "game_biz"
        case regionCode = "region_code"
        case regionName = "region_name"
        case uid
        case nickname
        case level
        case isChosen = "is_chosen"
        case isOfficial = "is_official"
        case updatedAt = "updated_at"
    }

    init(role: GameRole, updatedAt: Date = Date()) {
        accountID = role.accountID.uuidString
        accountRegion = role.accountRegion.rawValue
        gameID = role.game.rawValue
        gameBiz = role.gameBiz
        regionCode = role.regionCode
        regionName = role.regionName
        uid = role.uid
        nickname = role.nickname
        level = role.level
        isChosen = role.isChosen ? 1 : 0
        isOfficial = role.isOfficial ? 1 : 0
        self.updatedAt = updatedAt.timeIntervalSince1970
    }

    func toDomain() -> GameRole? {
        guard let accountUUID = UUID(uuidString: accountID),
            let region = AccountRegion(rawValue: accountRegion),
            let game = GameID(rawValue: gameID)
        else {
            return nil
        }
        return GameRole(
            accountID: accountUUID,
            accountRegion: region,
            game: game,
            gameBiz: gameBiz,
            regionCode: regionCode,
            regionName: regionName,
            uid: uid,
            nickname: nickname,
            level: level,
            isChosen: isChosen != 0,
            isOfficial: isOfficial != 0
        )
    }
}
