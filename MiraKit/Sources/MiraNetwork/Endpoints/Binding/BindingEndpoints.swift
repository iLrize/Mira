import Foundation
import MiraDomain

enum BindingEndpoints {
    static func cnRolesBySToken() -> EndpointSpec<GameRoleListDTO> {
        // CN 路径中 Stoken 为小写 t。
        EndpointSpec(
            region: .cn,
            host: .takumi,
            path: "/binding/api/getUserGameRolesByStoken",
            method: .get,
            profile: .appNative
        )
    }

    static func cnRolesByCookie() -> EndpointSpec<GameRoleListDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumi,
            path: "/binding/api/getUserGameRolesByCookie",
            method: .get,
            profile: .appNative,
            overrides: RequestOverrides(authMode: .webCookie, signMode: .unsigned)
        )
    }

    static func osRolesBySToken() -> EndpointSpec<GameRoleListDTO> {
        // OS 原生路径中 SToken 为大写 T，且主机位于 api-account-os.hoyolab.com。
        EndpointSpec(
            region: .os,
            host: .accountOS,
            path: "/binding/api/getUserGameRolesBySToken",
            method: .get,
            profile: .appNative
        )
    }

    static func osRolesByLtoken() -> EndpointSpec<GameRoleListDTO> {
        EndpointSpec(
            region: .os,
            host: .osTakumiLegacy,
            path: "/binding/api/getUserGameRolesByLtoken",
            method: .get,
            profile: .appNative,
            overrides: RequestOverrides(authMode: .ltokenOnly, signMode: .unsigned)
        )
    }
}

struct GameRoleListDTO: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let gameBiz: String
        let region: String
        let gameUID: String
        let nickname: String
        let level: Int
        let isChosen: Bool
        let regionName: String
        let isOfficial: Bool

        enum CodingKeys: String, CodingKey {
            case gameBiz = "game_biz"
            case region
            case gameUID = "game_uid"
            case nickname
            case level
            case isChosen = "is_chosen"
            case regionName = "region_name"
            case isOfficial = "is_official"
        }
    }

    let list: [Item]
}
