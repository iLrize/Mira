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
