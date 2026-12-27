import Foundation
import MiraDomain
import MiraNetwork

nonisolated enum GachaEndpoints {
    // MARK: - 抽卡 authkey 签发

    static func cnGenAuthKey(role: GameRole) throws -> EndpointSpec<GenAuthKeyResponseDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumi,
            path: "/binding/api/genAuthKey",
            method: .post,
            bodyData: try encodeAuthKeyBody(role: role),
            profile: .appNative
        )
    }

    static func osGenAuthKeyBySToken(role: GameRole) throws -> EndpointSpec<GenAuthKeyResponseDTO> {
        EndpointSpec(
            region: .os,
            host: .accountOS,
            path: "/binding/api/genAuthKey",
            method: .post,
            bodyData: try encodeAuthKeyBody(role: role),
            profile: .appNative
        )
    }

    static func osGenAuthKeyByCookieToken(role: GameRole) throws -> EndpointSpec<GenAuthKeyResponseDTO> {
        EndpointSpec(
            region: .os,
            host: .takumi,
            path: "/binding/api/genAuthKeyByCookieToken",
            method: .post,
            bodyData: try encodeAuthKeyBody(role: role),
            profile: .appNative,
            overrides: RequestOverrides(authMode: .cookieTokenOnly)
        )
    }

    // MARK: - 三款游戏独立抽卡日志端点

    static func genshinLogPage(
        authKey: GachaAuthKey,
        pool: GenshinPool,
        endID: String
    ) -> EndpointSpec<GachaLogPageDTO> {
        EndpointSpec(
            region: authKey.region,
            host: .operation(.genshin),
            path: "/gacha_info/api/getGachaLog",
            method: .get,
            queryItems: baseQueryItems(authKey: authKey, gachaType: pool.rawValue, endID: endID),
            profile: .operation
        )
    }

    /// 星铁 3.4+ 联动池 `21`/`22` 走 `/common/gacha_record/api/getLdGachaLog`，常规池走 `getGachaLog`。
    static func starRailLogPage(
        authKey: GachaAuthKey,
        pool: StarRailPool,
        endID: String
    ) -> EndpointSpec<GachaLogPageDTO> {
        let path =
            pool.usesCollabEndpoint
            ? "/common/gacha_record/api/getLdGachaLog"
            : "/common/gacha_record/api/getGachaLog"
        return EndpointSpec(
            region: authKey.region,
            host: .operation(.starRail),
            path: path,
            method: .get,
            queryItems: baseQueryItems(authKey: authKey, gachaType: pool.rawValue, endID: endID),
            profile: .operation
        )
    }

    /// 绝区零抽卡查询除 `gacha_type` 外还必须附带 `real_gacha_type`。
    static func zzzLogPage(
        authKey: GachaAuthKey,
        pool: ZZZPool,
        endID: String
    ) -> EndpointSpec<GachaLogPageDTO> {
        var items = baseQueryItems(authKey: authKey, gachaType: pool.rawValue, endID: endID)
        items.append(URLQueryItem(name: "real_gacha_type", value: pool.rawValue))
        return EndpointSpec(
            region: authKey.region,
            host: .operation(.zzz),
            path: "/common/gacha_record/api/getGachaLog",
            method: .get,
            queryItems: items,
            profile: .operation
        )
    }

    private static func encodeAuthKeyBody(role: GameRole) throws -> Data {
        try EndpointSpec<GenAuthKeyResponseDTO>.encodeJSONBody(
            GenAuthKeyRequestDTO(
                authAppID: "webview_gacha",
                gameBiz: role.gameBiz,
                gameUID: role.uid,
                region: role.regionCode
            )
        )
    }

    private static func baseQueryItems(authKey: GachaAuthKey, gachaType: String, endID: String) -> [URLQueryItem] {
        [
            URLQueryItem(name: "authkey", value: authKey.authKey),
            URLQueryItem(name: "authkey_ver", value: String(authKey.authKeyVersion)),
            URLQueryItem(name: "sign_type", value: String(authKey.signType)),
            URLQueryItem(name: "auth_appid", value: "webview_gacha"),
            URLQueryItem(name: "game_biz", value: authKey.gameBiz),
            URLQueryItem(name: "region", value: authKey.regionCode),
            URLQueryItem(name: "lang", value: authKey.lang),
            URLQueryItem(name: "gacha_type", value: gachaType),
            URLQueryItem(name: "size", value: "20"),
            URLQueryItem(name: "end_id", value: endID),
        ]
    }
}

private nonisolated struct GenAuthKeyRequestDTO: Encodable {
    let authAppID: String
    let gameBiz: String
    let gameUID: String
    let region: String

    enum CodingKeys: String, CodingKey {
        case authAppID = "auth_appid"
        case gameBiz = "game_biz"
        case gameUID = "game_uid"
        case region
    }
}

nonisolated struct GenAuthKeyResponseDTO: Decodable, Sendable {
    let authkeyVer: Int
    let signType: Int
    let authkey: String

    enum CodingKeys: String, CodingKey {
        case authkeyVer = "authkey_ver"
        case signType = "sign_type"
        case authkey
    }
}

nonisolated struct GachaLogPageDTO: Decodable, Sendable {
    nonisolated struct Item: Decodable, Sendable {
        let id: String
        let uid: String
        let gachaType: String
        let gachaID: String?
        let itemID: String
        let count: String
        let time: String
        let name: String
        let lang: String
        let itemType: String
        let rankType: String

        enum CodingKeys: String, CodingKey {
            case id
            case uid
            case gachaType = "gacha_type"
            case gachaID = "gacha_id"
            case itemID = "item_id"
            case count
            case time
            case name
            case lang
            case itemType = "item_type"
            case rankType = "rank_type"
        }
    }

    let list: [Item]
}
