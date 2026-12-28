import Foundation
import MiraDomain
import MiraNetwork

/// CN 三游戏资源月报端点规格：原神/星铁走 `H5Record` 且免 DS，绝区零走 `act.mihoyo.com` 并保留 `webDS2`。
nonisolated enum LedgerEndpoints {
    static func genshinMonthInfo(
        uid: String,
        region: String,
        month: String
    ) -> EndpointSpec<GenshinLedgerInfoDTO> {
        EndpointSpec(
            region: .cn,
            host: .hk4eAPI,
            path: "/event/ys_ledger/monthInfo",
            method: .get,
            queryItems: [
                URLQueryItem(name: "bind_uid", value: uid),
                URLQueryItem(name: "bind_region", value: region),
                URLQueryItem(name: "month", value: month.isEmpty ? "0" : month),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(signMode: .unsigned)
        )
    }

    static func genshinMonthDetail(
        uid: String,
        region: String,
        month: String,
        currencyType: LedgerCurrencyType,
        page: Int,
        pageSize: Int
    ) -> EndpointSpec<LedgerDetailResponseDTO> {
        EndpointSpec(
            region: .cn,
            host: .hk4eAPI,
            path: "/event/ys_ledger/monthDetail",
            method: .get,
            queryItems: [
                URLQueryItem(name: "bind_uid", value: uid),
                URLQueryItem(name: "bind_region", value: region),
                URLQueryItem(name: "month", value: month.isEmpty ? "0" : month),
                URLQueryItem(name: "type", value: String(currencyType.rawValue)),
                URLQueryItem(name: "current_page", value: String(page)),
                URLQueryItem(name: "page_size", value: String(pageSize)),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(signMode: .unsigned)
        )
    }

    static func starRailMonthInfo(
        uid: String,
        region: String,
        month: String
    ) -> EndpointSpec<StarRailLedgerInfoDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumi,
            path: "/event/srledger/month_info",
            method: .get,
            queryItems: [
                URLQueryItem(name: "uid", value: uid),
                URLQueryItem(name: "region", value: region),
                URLQueryItem(name: "month", value: month),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(signMode: .unsigned)
        )
    }

    static func starRailMonthDetail(
        uid: String,
        region: String,
        month: String,
        currencyType: LedgerCurrencyType,
        page: Int,
        pageSize: Int
    ) -> EndpointSpec<LedgerDetailResponseDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumi,
            path: "/event/srledger/month_detail",
            method: .get,
            queryItems: [
                URLQueryItem(name: "uid", value: uid),
                URLQueryItem(name: "region", value: region),
                URLQueryItem(name: "month", value: month),
                URLQueryItem(name: "type", value: String(currencyType.rawValue)),
                URLQueryItem(name: "current_page", value: String(page)),
                URLQueryItem(name: "page_size", value: String(pageSize)),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(signMode: .unsigned)
        )
    }

    /// 绝区零绳网月报走 `act.mihoyo.com` 战绩网关，保留 `H5Record` 默认 `webDS2`（4X 盐）签名并显式指定 `act.mihoyo.com` 来源头。
    static func zzzMonthInfo(
        uid: String,
        region: String,
        month: String
    ) -> EndpointSpec<ZZZLedgerInfoDTO> {
        EndpointSpec(
            region: .cn,
            host: .takumi,
            path: "/event/nap_ledger/month_info",
            method: .get,
            queryItems: [
                URLQueryItem(name: "uid", value: uid),
                URLQueryItem(name: "region", value: region),
                URLQueryItem(name: "month", value: month),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(
                extraHeaders: [
                    "Referer": "https://act.mihoyo.com/",
                    "Origin": "https://act.mihoyo.com",
                ],
                challengeGameID: "8"
            )
        )
    }

    static func zzzMonthDetail(
        uid: String,
        region: String,
        month: String,
        currencyType: LedgerCurrencyType,
        page: Int,
        pageSize: Int
    ) -> EndpointSpec<LedgerDetailResponseDTO> {
        let dataType = currencyType == .primary ? "PolychromesData" : "BooponsData"
        return EndpointSpec(
            region: .cn,
            host: .takumi,
            path: "/event/nap_ledger/month_detail",
            method: .get,
            queryItems: [
                URLQueryItem(name: "uid", value: uid),
                URLQueryItem(name: "region", value: region),
                URLQueryItem(name: "month", value: month),
                URLQueryItem(name: "type", value: dataType),
                URLQueryItem(name: "current_page", value: String(page)),
                URLQueryItem(name: "page_size", value: String(pageSize)),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(
                extraHeaders: [
                    "Referer": "https://act.mihoyo.com/",
                    "Origin": "https://act.mihoyo.com",
                ],
                challengeGameID: "8"
            )
        )
    }
}
