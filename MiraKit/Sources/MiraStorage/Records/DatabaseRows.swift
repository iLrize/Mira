import Foundation
import GRDB
import MiraDomain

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
