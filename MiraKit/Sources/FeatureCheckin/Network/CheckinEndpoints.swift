import Foundation
import MiraDomain
import MiraNetwork

nonisolated enum CheckinEndpoints {
    // MARK: - CN 签到（按角色 UID）

    static func cnInfo(
        role: GameRole,
        actID: String,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<CNCheckinInfoDTO> {
        EndpointSpec(
            region: .cn,
            host: .checkin,
            path: "/event/luna/\(role.game.rawValue)/info",
            method: .get,
            queryItems: [
                URLQueryItem(name: "lang", value: "zh-cn"),
                URLQueryItem(name: "act_id", value: actID),
                URLQueryItem(name: "region", value: role.regionCode),
                URLQueryItem(name: "uid", value: role.uid),
            ],
            profile: .checkin,
            overrides: RequestOverrides(
                extraHeaders: ["x-rpc-signgame": role.game.rawValue],
                timeoutSeconds: timeoutSeconds
            )
        )
    }

    /// CN 签到 `region` / `uid` 须放 JSON body，放 query 会返回 `-400005`。
    static func cnSign(
        role: GameRole,
        actID: String,
        timeoutSeconds: TimeInterval? = nil
    ) throws -> EndpointSpec<SignResponseDTO> {
        let body = try EndpointSpec<SignResponseDTO>.encodeJSONBody([
            "act_id": actID,
            "region": role.regionCode,
            "uid": role.uid,
            "lang": "zh-cn",
        ])
        return EndpointSpec(
            region: .cn,
            host: .checkin,
            path: "/event/luna/\(role.game.rawValue)/sign",
            method: .post,
            bodyData: body,
            profile: .checkin,
            overrides: RequestOverrides(
                extraHeaders: ["x-rpc-signgame": role.game.rawValue],
                timeoutSeconds: timeoutSeconds
            )
        )
    }

    // MARK: - OS 签到与补签（按通行证账号）

    /// OS 崩坏3（`/event/mani/info`）响应平铺且无补签结构。
    static func osHonkai3Info(
        actID: String,
        lang: String,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<CNCheckinInfoDTO> {
        let route = osRoute(for: .honkai3)
        let headers = route.signgame.map { ["x-rpc-signgame": $0] } ?? [:]
        return EndpointSpec(
            region: .os,
            host: .checkin,
            path: "\(route.prefix)/info",
            method: .get,
            queryItems: [
                URLQueryItem(name: "act_id", value: actID),
                URLQueryItem(name: "lang", value: lang),
            ],
            profile: .checkin,
            overrides: RequestOverrides(extraHeaders: headers, timeoutSeconds: timeoutSeconds)
        )
    }

    static func osCircleInfo(
        game: GameID,
        actID: String,
        lang: String,
        timeoutSeconds: TimeInterval? = nil
    ) -> EndpointSpec<OSCircleInfoDTO> {
        let route = osRoute(for: game)
        let headers = route.signgame.map { ["x-rpc-signgame": $0] } ?? [:]
        return EndpointSpec(
            region: .os,
            host: .checkin,
            path: "\(route.prefix)/circle/info",
            method: .get,
            queryItems: [
                URLQueryItem(name: "act_id", value: actID),
                URLQueryItem(name: "lang", value: lang),
            ],
            profile: .checkin,
            overrides: RequestOverrides(extraHeaders: headers, timeoutSeconds: timeoutSeconds)
        )
    }

    static func osSign(
        game: GameID,
        actID: String,
        lang: String,
        timeoutSeconds: TimeInterval? = nil
    ) throws -> EndpointSpec<SignResponseDTO> {
        let route = osRoute(for: game)
        var headers: [String: String] = [:]
        if let signgame = route.signgame {
            headers["x-rpc-signgame"] = signgame
        }
        // 对齐 OS 4.27.0 拦截器：除崩坏3外首次签到即声明支持极验 v4。
        if game != .honkai3 {
            headers["x-rpc-gt_version"] = "v4"
        }
        let body = try EndpointSpec<SignResponseDTO>.encodeJSONBody(["act_id": actID, "lang": lang])
        return EndpointSpec(
            region: .os,
            host: .checkin,
            path: "\(route.prefix)/sign",
            method: .post,
            queryItems: [URLQueryItem(name: "lang", value: lang)],
            bodyData: body,
            profile: .checkin,
            overrides: RequestOverrides(extraHeaders: headers, timeoutSeconds: timeoutSeconds)
        )
    }

    static func osResign(
        game: GameID,
        actID: String,
        lang: String
    ) throws -> EndpointSpec<EmptyDTO> {
        let route = osRoute(for: game)
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody(["act_id": actID])
        let headers = route.signgame.map { ["x-rpc-signgame": $0] } ?? [:]
        return EndpointSpec(
            region: .os,
            host: .checkin,
            path: "\(route.prefix)/resign",
            method: .post,
            queryItems: [URLQueryItem(name: "lang", value: lang)],
            bodyData: body,
            profile: .checkin,
            overrides: RequestOverrides(extraHeaders: headers)
        )
    }

    static func osRoute(for game: GameID) -> (prefix: String, signgame: String?) {
        switch game {
        case .genshin: ("/event/sol", "hk4e")
        case .starRail: ("/event/luna/hkrpg/os", "hkrpg")
        case .tearsOfThemis: ("/event/luna/nxx/os", "nxx")
        case .zzz: ("/event/luna/zzz/os", "zzz")
        case .petitPlanet: ("/event/luna/hyg/os", "hyg")
        case .honkai3: ("/event/mani", "bh3")
        case .honkai2: ("/event/luna/bh2/os", "bh2")
        }
    }
}

// MARK: - 签到响应 DTO

nonisolated struct CNCheckinInfoDTO: Decodable, Sendable {
    let totalSignDay: Int
    let today: String?
    let isSign: Bool
    let signCntMissed: Int?

    enum CodingKeys: String, CodingKey {
        case totalSignDay = "total_sign_day"
        case today
        case isSign = "is_sign"
        case signCntMissed = "sign_cnt_missed"
    }
}

nonisolated struct OSCircleInfoDTO: Decodable, Sendable {
    nonisolated struct SignInfo: Decodable, Sendable {
        let isSign: Bool
        let totalSignDay: Int
        let signCntMissed: Int?

        enum CodingKeys: String, CodingKey {
            case isSign = "is_sign"
            case totalSignDay = "total_sign_day"
            case signCntMissed = "sign_cnt_missed"
        }
    }

    nonisolated struct ResignInfo: Decodable, Sendable {
        let resign: Bool
        let qualityCnt: Int
        let resignCntDaily: Int
        let resignLimitDaily: Int
        let resignCntMonthly: Int
        let resignLimitMonthly: Int

        enum CodingKeys: String, CodingKey {
            case resign
            case qualityCnt = "quality_cnt"
            case resignCntDaily = "resign_cnt_daily"
            case resignLimitDaily = "resign_limit_daily"
            case resignCntMonthly = "resign_cnt_monthly"
            case resignLimitMonthly = "resign_limit_monthly"
        }
    }

    let signInfo: SignInfo
    let resignInfo: ResignInfo?

    enum CodingKeys: String, CodingKey {
        case signInfo = "sign_info"
        case resignInfo = "resign_info"
    }
}

nonisolated struct SignResponseDTO: Decodable, Sendable {
    nonisolated struct V4Info: Decodable, Sendable {
        let captchaID: String?
        let riskType: String?

        enum CodingKeys: String, CodingKey {
            case captchaID = "captcha_id"
            case riskType = "risk_type"
        }
    }

    nonisolated struct NestedGTResult: Decodable, Sendable {
        let isRisk: Bool?
        let gt: String?
        let challenge: String?
        let v4Info: V4Info?

        enum CodingKeys: String, CodingKey {
            case isRisk = "is_risk"
            case gt
            case challenge
            case v4Info = "v4_info"
        }
    }

    let isRisk: Bool?
    let gt: String?
    let challenge: String?
    let geetestV4: V4Info?
    let v4Info: V4Info?
    /// OS 原神将风控结构嵌套在 `gt_result` 内，其余游戏平铺在顶层。
    let gtResult: NestedGTResult?

    enum CodingKeys: String, CodingKey {
        case isRisk = "is_risk"
        case gt
        case challenge
        case geetestV4 = "geetest_v4"
        case v4Info = "v4_info"
        case gtResult = "gt_result"
    }

    func extractCaptchaChallenge(target: CheckinTarget) -> CaptchaChallenge? {
        let triggered = (isRisk ?? false) || (gtResult?.isRisk ?? false)
        guard triggered else {
            return nil
        }
        let title = target.roleNickname ?? target.game.rawValue.uppercased()
        if let v4 = geetestV4 ?? v4Info ?? gtResult?.v4Info, let captchaID = v4.captchaID, !captchaID.isEmpty {
            return CaptchaChallenge(
                version: .v4,
                region: target.region,
                contextTitle: title,
                captchaID: captchaID,
                riskType: v4.riskType
            )
        }
        let v3GT = gt ?? gtResult?.gt
        let v3Challenge = challenge ?? gtResult?.challenge
        guard let v3GT, !v3GT.isEmpty, let v3Challenge, !v3Challenge.isEmpty else {
            return nil
        }
        return CaptchaChallenge(
            version: .v3,
            region: target.region,
            contextTitle: title,
            gt: v3GT,
            challenge: v3Challenge
        )
    }
}
