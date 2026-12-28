import Foundation
import MiraDomain
import MiraNetwork

nonisolated enum NotesEndpoints {
    // MARK: - CN 原生小组件通道（AppNative + AppDS2 + stoken，实测零风控）

    static func cnGenshinWidget(timeoutSeconds: TimeInterval? = nil) -> EndpointSpec<CNGenshinNoteDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumiRecord,
            path: "/game_record/app/genshin/aapi/widget/v2",
            method: .get,
            profile: .appNative,
            overrides: RequestOverrides(
                authMode: .appSToken,
                signMode: .appDS2,
                extraHeaders: ["Referer": "https://app.mihoyo.com"],
                timeoutSeconds: timeoutSeconds
            )
        )
    }

    static func cnStarRailWidget(timeoutSeconds: TimeInterval? = nil) -> EndpointSpec<CNStarRailNoteDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumiRecord,
            path: "/game_record/app/hkrpg/aapi/widget",
            method: .get,
            profile: .appNative,
            overrides: RequestOverrides(
                authMode: .appSToken,
                signMode: .appDS2,
                extraHeaders: ["Referer": "https://app.mihoyo.com"],
                timeoutSeconds: timeoutSeconds
            )
        )
    }

    static func cnZZZWidget(timeoutSeconds: TimeInterval? = nil) -> EndpointSpec<CNZZZNoteDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumiRecord,
            path: "/event/game_record_zzz/api/zzz/widget",
            method: .get,
            profile: .appNative,
            overrides: RequestOverrides(
                authMode: .appSToken,
                signMode: .appDS2,
                extraHeaders: ["Referer": "https://app.mihoyo.com"],
                timeoutSeconds: timeoutSeconds
            )
        )
    }

    // MARK: - CN H5 实时便笺通道（备选：网页授权或非默认角色）

    static func cnGenshinDailyNote(
        roleUID: String,
        server: String,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<CNGenshinNoteDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumiRecord,
            path: "/game_record/app/genshin/api/dailyNote",
            method: .get,
            queryItems: [
                URLQueryItem(name: "role_id", value: roleUID),
                URLQueryItem(name: "server", value: server),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(
                authMode: .webCookie,
                signMode: .webDS2,
                timeoutSeconds: timeoutSeconds,
                challengeGameID: "2"
            )
        )
    }

    static func cnStarRailNote(
        roleUID: String,
        server: String,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<CNStarRailNoteDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumiRecord,
            path: "/game_record/app/hkrpg/api/note",
            method: .get,
            queryItems: [
                URLQueryItem(name: "role_id", value: roleUID),
                URLQueryItem(name: "server", value: server),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(
                authMode: .webCookie,
                signMode: .webDS2,
                timeoutSeconds: timeoutSeconds,
                challengeGameID: "6"
            )
        )
    }

    static func cnZZZNote(
        roleUID: String,
        server: String,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<CNZZZNoteDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumiRecord,
            path: "/event/game_record_zzz/api/zzz/note",
            method: .get,
            queryItems: [
                URLQueryItem(name: "role_id", value: roleUID),
                URLQueryItem(name: "server", value: server),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(
                authMode: .webCookie,
                signMode: .webDS2,
                timeoutSeconds: timeoutSeconds,
                challengeGameID: "8"
            )
        )
    }

    // MARK: - OS HoYoLAB 原生小组件通道（支持 stoken 与 webCookie 两种鉴权态）

    static func osGenshinWidgetV2(
        authMode: AuthMode,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<OSGenshinWidgetV2DTO> {
        EndpointSpec(
            region: .os,
            host: .takumiRecord,
            path: "/community/apihub/api/widget/data",
            method: .get,
            queryItems: [URLQueryItem(name: "game_id", value: "2")],
            profile: .appNative,
            overrides: RequestOverrides(
                authMode: authMode,
                signMode: .appDS2,
                timeoutSeconds: timeoutSeconds
            )
        )
    }

    static func osStarRailWidget(
        authMode: AuthMode,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<OSStarRailWidgetDTO> {
        EndpointSpec(
            region: .os,
            host: .takumiRecord,
            path: "/community/apihub/api/hsr_widget",
            method: .get,
            profile: .appNative,
            overrides: RequestOverrides(
                authMode: authMode,
                signMode: .appDS2,
                timeoutSeconds: timeoutSeconds
            )
        )
    }

    static func osZZZWidget(
        authMode: AuthMode,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<CNZZZNoteDTO> {
        EndpointSpec(
            region: .os,
            host: .takumiRecord,
            path: "/community/painter/api/nap_widget",
            method: .get,
            profile: .appNative,
            overrides: RequestOverrides(
                authMode: authMode,
                signMode: .appDS2,
                timeoutSeconds: timeoutSeconds
            )
        )
    }
}
