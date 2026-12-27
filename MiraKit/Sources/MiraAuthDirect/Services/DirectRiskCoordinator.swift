import Foundation
import MiraDomain
import MiraNetwork
import MiraUI

/// 解析后的 `x-rpc-verify` 信封：区分 CN 外层登录票据 `outerActionTicket` 与内层风控票据 `innerTicket`。
public nonisolated struct ParsedVerifyHeader: Sendable, Equatable, Hashable {
    public let outerActionTicket: String?
    public let riskTicket: String?
    public let innerTicket: String
    public let verifyStr: String
    public let verifyType: Int
    public let actionType: String

    public init(
        outerActionTicket: String?,
        riskTicket: String?,
        innerTicket: String,
        verifyStr: String,
        verifyType: Int,
        actionType: String
    ) {
        self.outerActionTicket = outerActionTicket
        self.riskTicket = riskTicket
        self.innerTicket = innerTicket
        self.verifyStr = verifyStr
        self.verifyType = verifyType
        self.actionType = actionType
    }
}

/// 登录二验状态机编排器（CN `-3235` / OS `-3239,-3240`）。
@MainActor
public final class DirectRiskCoordinator {
    private let directAuthAPI: PorteDirectAuthAPI
    private let captchaSolver: any CaptchaSolving
    private let verifier: any IdentityVerifying

    public init(
        directAuthAPI: PorteDirectAuthAPI,
        captchaSolver: any CaptchaSolving,
        verifier: any IdentityVerifying
    ) {
        self.directAuthAPI = directAuthAPI
        self.captchaSolver = captchaSolver
        self.verifier = verifier
    }

    /// 响应 CN `-3235`（`markRiskAction(action_ticket, risk_ticket)` → 核验内层 `innerTicket` → `checkRiskVerified`）
    /// 与 OS `-3239/-3240`（核验内层 `innerTicket` → 原样附带原 `x-rpc-verify` 头重发登录请求）。
    public func resolveLoginRisk(
        payload: VerificationPayload,
        ephemeralSession: AccountSession,
        retryOSLogin: @escaping @Sendable (_ verifyHeader: String) async throws -> PorteLoginOutput
    ) async throws -> PorteLoginOutput {
        guard let parsed = Self.parseVerifyHeader(payload.rawVerifyHeader) else {
            throw MiraError.riskVerificationRequired(payload)
        }

        if payload.region == .cn {
            guard let outerActionTicket = parsed.outerActionTicket, !outerActionTicket.isEmpty else {
                throw MiraError.riskVerificationRequired(payload)
            }
            try await directAuthAPI.markCNRiskAction(
                actionTicket: outerActionTicket,
                riskTicket: parsed.innerTicket,
                ephemeralSession: ephemeralSession
            )
        }

        if parsed.verifyType == 1 {
            // verify_type == 1：走 SmartCaptcha（纯 Base64 核销，无 session_id; 前缀）。
            let aigis = try await directAuthAPI.createSmartCaptcha(
                region: payload.region,
                ticket: parsed.innerTicket,
                ephemeralSession: ephemeralSession
            )
            let challenge = aigis.toCaptchaChallenge(
                region: payload.region,
                contextTitle: payload.region == .cn
                    ? String(localized: .authCaptchaCn) : String(localized: .authCaptchaOs)
            )
            let solution = try await captchaSolver.solve(challenge)
            try await directAuthAPI.checkSmartCaptcha(
                region: payload.region,
                ticket: parsed.innerTicket,
                rawResultJSON: solution.rawResultJSON,
                ephemeralSession: ephemeralSession
            )
        } else {
            let bindPhoneFallbackURL: URL? =
                if payload.region == .cn, parsed.verifyType == 3 {
                    Self.makeCNBindMobileURL(ticket: parsed.innerTicket, session: ephemeralSession)
                } else {
                    nil
                }
            let outcome = try await verifier.verify(
                VerificationRequest(
                    region: payload.region,
                    actionTicket: parsed.innerTicket,
                    actionType: parsed.actionType,
                    verifyStr: parsed.verifyStr,
                    ephemeralSession: ephemeralSession,
                    fallbackURL: bindPhoneFallbackURL
                )
            )
            guard outcome == .verified else {
                throw MiraError.verificationCancelled
            }
        }

        if payload.region == .cn {
            guard let outerActionTicket = parsed.outerActionTicket else {
                throw MiraError.riskVerificationRequired(payload)
            }
            // CN -3235 核验通过后直接由 checkRiskVerified 返回 LoginEntity，不重发原登录接口。
            return try await directAuthAPI.checkCNRiskVerified(
                actionTicket: outerActionTicket,
                ephemeralSession: ephemeralSession
            )
        }

        return try await retryOSLogin(payload.rawVerifyHeader)
    }

    public nonisolated static func parseVerifyHeader(_ raw: String) -> ParsedVerifyHeader? {
        guard let data = raw.data(using: .utf8),
            let outer = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }

        let outerActionTicket = (outer["action_ticket"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let riskTicket = (outer["risk_ticket"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let verifyStr = outer["verify_str"] as? String ?? ""

        let innerDict: [String: Any]
        if let innerData = verifyStr.data(using: .utf8),
            let parsedInner = try? JSONSerialization.jsonObject(with: innerData) as? [String: Any]
        {
            innerDict = parsedInner
        } else {
            innerDict = [:]
        }

        // CN 响应可能在 risk_actions[] 给出 1-2 个可选核验项，优先取首选操作项，否则回退至内层顶层 ticket。
        let firstAction = (innerDict["risk_actions"] as? [[String: Any]])?.first
        let innerTicket =
            (firstAction?["ticket"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (innerDict["ticket"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? outerActionTicket
            ?? riskTicket
            ?? ""
        guard !innerTicket.isEmpty else {
            return nil
        }

        let verifyType =
            parseInt(firstAction?["verify_type"])
            ?? parseInt(innerDict["verify_type"])
            ?? parseInt(outer["verify_type"])
            ?? 2

        let actionType =
            (innerDict["action_type"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? "verify_for_component"

        return ParsedVerifyHeader(
            outerActionTicket: outerActionTicket,
            riskTicket: riskTicket,
            innerTicket: innerTicket,
            verifyStr: verifyStr,
            verifyType: verifyType,
            actionType: actionType
        )
    }

    private nonisolated static func parseInt(_ raw: Any?) -> Int? {
        if let intVal = raw as? Int {
            return intVal
        }
        if let strVal = raw as? String, let parsed = Int(strVal) {
            return parsed
        }
        return nil
    }

    private static func makeCNBindMobileURL(ticket: String, session: AccountSession) -> URL? {
        var components = URLComponents(string: "https://user.mihoyo.com/login-platform/mobile.html")
        components?.queryItems = [
            URLQueryItem(name: "client_type", value: session.deviceState.platform.rawValue),
            URLQueryItem(name: "game_biz", value: "bbs_cn"),
            URLQueryItem(name: "app_id", value: BundledProtocolConfig.cnBundle.porteAppID),
            URLQueryItem(name: "app_version", value: BundledProtocolConfig.cnBundle.appVersion),
            URLQueryItem(name: "layout", value: "2"),
        ]
        components?.fragment = "/bind/mobile?tid=\(ticket)"
        return components?.url
    }
}
