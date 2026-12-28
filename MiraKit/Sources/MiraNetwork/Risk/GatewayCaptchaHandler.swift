import Foundation
import MiraDomain

/// 通用 HTTP 网关极验处理器（Porte `-3101`、BBS `1028`/`1034`、H5 战绩 `10035`/`5003`/`1034`）。
enum GatewayCaptchaHandler {
    static func resolveIfApplicable<DTO>(
        endpoint: EndpointSpec<DTO>,
        retcode: Int,
        responseHeaders: [String: String],
        auth: RequestAuthContext,
        session: AccountSession?,
        solver: any CaptchaSolving,
        executor: CoreTransportExecutor
    ) async throws -> [String: String]? {
        // 网关 A1：Porte -3101（响应头 x-rpc-aigis 内嵌二次 JSON）。
        if endpoint.profile == .porte, retcode == -3101,
            let rawHeader = responseHeaders["x-rpc-aigis"],
            let aigis = parseAigisHeader(rawHeader)
        {
            let challenge = aigis.toCaptchaChallenge(
                region: endpoint.region,
                contextTitle: session?.effectiveDisplayName ?? endpoint.region.rawValue.uppercased()
            )
            let solution = try await solver.solve(challenge)
            let encoded = Data(solution.rawResultJSON.utf8).base64EncodedString()
            return ["x-rpc-aigis": "\(aigis.sessionID);\(encoded)"]
        }

        // 网关 B：BBS 社区 1028 / 1034 极验 v4。
        if endpoint.profile == .appNative, retcode == 1_028 || retcode == 1_034 {
            return try await solveBBSCaptcha(
                region: endpoint.region,
                isHighRisk: retcode == 1_034,
                auth: auth,
                session: session,
                solver: solver,
                executor: executor
            )
        }

        // 网关 C1 / C2：H5 战绩 10035 / 5003 / 1034 极验 v4。
        if endpoint.profile == .h5Record, retcode == 10_035 || retcode == 5_003 || retcode == 1_034 {
            return try await solveH5RecordCaptcha(
                endpoint: endpoint,
                traceID: responseHeaders["x-trace-id"] ?? "",
                auth: auth,
                session: session,
                solver: solver,
                executor: executor
            )
        }

        return nil
    }

    private static func solveBBSCaptcha(
        region: AccountRegion,
        isHighRisk: Bool,
        auth: RequestAuthContext,
        session: AccountSession?,
        solver: any CaptchaSolving,
        executor: CoreTransportExecutor
    ) async throws -> [String: String] {
        let contextTitle = session?.effectiveDisplayName ?? region.rawValue.uppercased()
        if region == .cn {
            let createSpec = EndpointSpec<CNBBSCreateVerificationDTO>(
                region: .cn,
                host: .bbs,
                path: "/misc/api/createVerification",
                method: .get,
                queryItems: [
                    URLQueryItem(name: "is_high", value: isHighRisk ? "true" : "false"),
                    URLQueryItem(name: "captcha_version", value: "v4"),
                ],
                profile: .appNative
            )
            let created = try await executor.execute(createSpec, auth: auth, maxRetries: 0)
            let solution = try await solveV4(
                region: .cn,
                contextTitle: contextTitle,
                captchaID: created.captchaID,
                riskType: created.riskType,
                solver: solver
            )
            let verifyBody = try EndpointSpec<CNBBSVerifyResponseDTO>.encodeJSONBody(
                BBSVerifyRequestDTO(from: solution)
            )
            let verifySpec = EndpointSpec<CNBBSVerifyResponseDTO>(
                region: .cn,
                host: .bbs,
                path: "/misc/api/verifyVerification",
                method: .post,
                bodyData: verifyBody,
                profile: .appNative
            )
            let verified = try await executor.execute(verifySpec, auth: auth, maxRetries: 0)
            return ["x-rpc-challenge": verified.challenge]
        }

        let createSpec = EndpointSpec<OSBBSCreateVerificationDTO>(
            region: .os,
            host: .bbs,
            path: "/community/misc/api/create_verification",
            method: .get,
            queryItems: [URLQueryItem(name: "captcha_version", value: "v4")],
            profile: .appNative
        )
        let created = try await executor.execute(createSpec, auth: auth, maxRetries: 0)
        let solution = try await solveV4(
            region: .os,
            contextTitle: contextTitle,
            captchaID: created.v4?.captchaID,
            riskType: nil,
            solver: solver
        )
        let verifyBody = try EndpointSpec<EmptyDTO>.encodeJSONBody(BBSVerifyRequestDTO(from: solution))
        let verifySpec = EndpointSpec<EmptyDTO>(
            region: .os,
            host: .bbs,
            path: "/community/misc/api/verify_verification",
            method: .post,
            bodyData: verifyBody,
            profile: .appNative
        )
        _ = try await executor.execute(verifySpec, auth: auth, maxRetries: 0)
        // OS BBS 核销后服务端直接解除会话风控，无需附带额外极验头。
        return [:]
    }

    private static func solveH5RecordCaptcha<DTO>(
        endpoint: EndpointSpec<DTO>,
        traceID: String,
        auth: RequestAuthContext,
        session: AccountSession?,
        solver: any CaptchaSolving,
        executor: CoreTransportExecutor
    ) async throws -> [String: String] {
        let contextTitle = session?.effectiveDisplayName ?? endpoint.region.rawValue.uppercased()
        let isCNGenshin = endpoint.region == .cn && endpoint.overrides.challengeGameID == "2"

        if isCNGenshin {
            let traceHeaders = [
                "x-rpc-challenge_path": endpoint.path,
                "x-rpc-challenge_trace": traceID,
            ]
            let createSpec = EndpointSpec<CNCardCreateVerificationDTO>(
                region: .cn,
                host: .takumiRecord,
                path: "/game_record/app/card/wapi/createVerification",
                method: .get,
                queryItems: [
                    URLQueryItem(name: "is_high", value: "true"),
                    URLQueryItem(name: "captcha_version", value: "v4"),
                ],
                profile: .h5Record,
                overrides: RequestOverrides(extraHeaders: traceHeaders)
            )
            let created = try await executor.execute(createSpec, auth: auth, maxRetries: 0)
            let solution = try await solveV4(
                region: .cn,
                contextTitle: contextTitle,
                captchaID: created.v4?.captchaID ?? created.captchaID,
                riskType: created.v4?.riskType ?? created.riskType,
                solver: solver
            )
            let verifyBody = try EndpointSpec<CNBBSVerifyResponseDTO>.encodeJSONBody(
                CNCardVerifyRequestDTO(captchaVersion: "v4", v4: GeeTestV4ProofDTO(from: solution))
            )
            let verifySpec = EndpointSpec<CNBBSVerifyResponseDTO>(
                region: .cn,
                host: .takumiRecord,
                path: "/game_record/app/card/wapi/verifyVerification",
                method: .post,
                bodyData: verifyBody,
                profile: .h5Record,
                overrides: RequestOverrides(extraHeaders: traceHeaders)
            )
            let verified = try await executor.execute(verifySpec, auth: auth, maxRetries: 0)
            return ["x-rpc-challenge": verified.challenge]
        }

        let gameID = endpoint.overrides.challengeGameID ?? "2"
        let appKey = toolcomAppKey(for: gameID)
        let traceHeaders = [
            "x-rpc-challenge_game": gameID,
            "x-rpc-challenge_path": endpoint.path,
            "x-rpc-challenge_trace": traceID,
            "x-rpc-gt_version": "v4",
        ]
        let riskHost: EndpointHost = endpoint.region == .cn ? .takumi : .checkin
        let createSpec = EndpointSpec<ToolcomCreateGeetestDTO>(
            region: endpoint.region,
            host: riskHost,
            path: "/event/toolcomsrv/risk/createGeetest",
            method: .get,
            queryItems: [
                URLQueryItem(name: "app_key", value: appKey),
                URLQueryItem(name: "is_high", value: "true"),
            ],
            profile: .h5Record,
            overrides: RequestOverrides(extraHeaders: traceHeaders)
        )
        let created = try await executor.execute(createSpec, auth: auth, maxRetries: 0)
        let solution = try await solveV4(
            region: endpoint.region,
            contextTitle: contextTitle,
            captchaID: created.v4?.captchaID,
            riskType: created.v4?.riskType,
            solver: solver
        )
        let verifyBody = try EndpointSpec<CNBBSVerifyResponseDTO>.encodeJSONBody(
            ToolcomVerifyRequestDTO(gtVersion: "v4", appKey: appKey, v4: GeeTestV4ProofDTO(from: solution))
        )
        let verifySpec = EndpointSpec<CNBBSVerifyResponseDTO>(
            region: endpoint.region,
            host: riskHost,
            path: "/event/toolcomsrv/risk/verifyGeetest",
            method: .post,
            bodyData: verifyBody,
            profile: .h5Record,
            overrides: RequestOverrides(extraHeaders: traceHeaders)
        )
        let verified = try await executor.execute(verifySpec, auth: auth, maxRetries: 0)
        return ["x-rpc-challenge": verified.challenge]
    }

    private static func solveV4(
        region: AccountRegion,
        contextTitle: String,
        captchaID: String?,
        riskType: String?,
        solver: any CaptchaSolving
    ) async throws -> CaptchaSolution {
        try await solver.solve(
            CaptchaChallenge(
                version: .v4,
                region: region,
                contextTitle: contextTitle,
                captchaID: captchaID,
                riskType: riskType
            )
        )
    }

    private static func toolcomAppKey(for gameID: String) -> String {
        switch gameID {
        case "6": "hkrpg_game_record"
        case "8": "game_record_zzz"
        default: "genshin_game_record"
        }
    }
}

// MARK: - 网关极验内部 DTO

private struct CNBBSCreateVerificationDTO: Decodable, Sendable {
    let captchaID: String?
    let riskType: String?

    enum CodingKeys: String, CodingKey {
        case captchaID = "captcha_id"
        case riskType = "risk_type"
    }
}

private struct OSBBSCreateVerificationDTO: Decodable, Sendable {
    struct V4Info: Decodable, Sendable {
        let captchaID: String?

        enum CodingKeys: String, CodingKey {
            case captchaID = "captcha_id"
        }
    }

    let v4: V4Info?
}

private struct CNBBSVerifyResponseDTO: Decodable, Sendable {
    let challenge: String
}

private struct BBSVerifyRequestDTO: Encodable {
    let captchaVersion: String
    let lotNumber: String
    let captchaOutput: String
    let passToken: String
    let genTime: String

    init(from solution: CaptchaSolution) {
        self.captchaVersion = "v4"
        self.lotNumber = solution.lotNumber ?? ""
        self.captchaOutput = solution.captchaOutput ?? ""
        self.passToken = solution.passToken ?? ""
        self.genTime = solution.genTime ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case captchaVersion = "captcha_version"
        case lotNumber = "lot_number"
        case captchaOutput = "captcha_output"
        case passToken = "pass_token"
        case genTime = "gen_time"
    }
}

private struct GeeTestV4ProofDTO: Encodable {
    let lotNumber: String
    let captchaOutput: String
    let passToken: String
    let genTime: String

    init(from solution: CaptchaSolution) {
        self.lotNumber = solution.lotNumber ?? ""
        self.captchaOutput = solution.captchaOutput ?? ""
        self.passToken = solution.passToken ?? ""
        self.genTime = solution.genTime ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case lotNumber = "lot_number"
        case captchaOutput = "captcha_output"
        case passToken = "pass_token"
        case genTime = "gen_time"
    }
}

private struct CNCardCreateVerificationDTO: Decodable, Sendable {
    struct V4Info: Decodable, Sendable {
        let captchaID: String?
        let riskType: String?

        enum CodingKeys: String, CodingKey {
            case captchaID = "captcha_id"
            case riskType = "risk_type"
        }
    }

    let captchaID: String?
    let riskType: String?
    let v4: V4Info?

    enum CodingKeys: String, CodingKey {
        case captchaID = "captcha_id"
        case riskType = "risk_type"
        case v4
    }
}

private struct CNCardVerifyRequestDTO: Encodable {
    let captchaVersion: String
    let v4: GeeTestV4ProofDTO

    enum CodingKeys: String, CodingKey {
        case captchaVersion = "captcha_version"
        case v4
    }
}

private struct ToolcomCreateGeetestDTO: Decodable, Sendable {
    struct V4Info: Decodable, Sendable {
        let captchaID: String?
        let riskType: String?

        enum CodingKeys: String, CodingKey {
            case captchaID = "captcha_id"
            case riskType = "risk_type"
        }
    }

    let v4: V4Info?
}

private struct ToolcomVerifyRequestDTO: Encodable {
    let gtVersion: String
    let appKey: String
    let v4: GeeTestV4ProofDTO

    enum CodingKeys: String, CodingKey {
        case gtVersion = "gt_version"
        case appKey = "app_key"
        case v4
    }
}
