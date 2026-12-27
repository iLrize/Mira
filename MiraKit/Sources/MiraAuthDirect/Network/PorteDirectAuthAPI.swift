import Foundation
import MiraDomain
import MiraNetwork

/// 直连认证、SmartCaptcha 与 ActionTicket 二验网络服务。
public nonisolated final class PorteDirectAuthAPI: Sendable {
    private let pipeline: RequestPipeline

    public init(pipeline: RequestPipeline) {
        self.pipeline = pipeline
    }

    public func resolvedOSPassportRegion(for ephemeralSession: AccountSession) -> PassportRegion {
        pipeline.executor.resolvedEphemeralOSRegion(for: ephemeralSession.deviceState.porteDeviceID)
            ?? ephemeralSession.regionContext.osPassportRegion
            ?? .sg
    }

    // MARK: - 账密与短信登录

    public func loginByPassword(
        region: AccountRegion,
        account: String,
        password: String,
        ephemeralSession: AccountSession,
        verifyHeader: String? = nil
    ) async throws -> PorteLoginOutput {
        let encryptedAccount = try RSACipher.encrypt(account, region: region)
        let encryptedPassword = try RSACipher.encrypt(password, region: region)
        let spec: EndpointSpec<PorteLoginEntityDTO>
        switch region {
        case .cn:
            spec = try CNDirectAuthEndpoints.loginByPassword(
                encryptedAccount: encryptedAccount,
                encryptedPassword: encryptedPassword
            )
        case .os:
            spec = try OSDirectAuthEndpoints.appLoginByPassword(
                encryptedAccount: encryptedAccount,
                encryptedPassword: encryptedPassword
            )
        }
        let retryHeaders = verifyHeader.map { ["x-rpc-verify": $0] } ?? [:]
        let dto = try await pipeline.execute(
            spec,
            auth: .ephemeral(ephemeralSession),
            extraRetryHeaders: retryHeaders
        )
        return try dto.toDomain(endpoint: spec.path)
    }

    public func createCNLoginCaptcha(
        areaCode: String,
        mobile: String,
        ephemeralSession: AccountSession
    ) async throws -> SendMobileCaptchaOutput {
        let spec = try CNDirectAuthEndpoints.createLoginCaptcha(
            encryptedAreaCode: try RSACipher.encrypt(areaCode, region: .cn),
            encryptedMobile: try RSACipher.encrypt(mobile, region: .cn)
        )
        let dto = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
        return SendMobileCaptchaOutput(actionType: dto.actionType, countdown: dto.countdown ?? 60)
    }

    public func loginCNByMobileCaptcha(
        areaCode: String,
        mobile: String,
        captcha: String,
        actionType: String,
        ephemeralSession: AccountSession
    ) async throws -> PorteLoginOutput {
        let spec = try CNDirectAuthEndpoints.loginByMobileCaptcha(
            encryptedAreaCode: try RSACipher.encrypt(areaCode, region: .cn),
            encryptedMobile: try RSACipher.encrypt(mobile, region: .cn),
            captcha: captcha,
            actionType: actionType
        )
        let dto = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
        return try dto.toDomain(endpoint: spec.path)
    }

    // MARK: - CN `-3235` 风控状态机接口

    public func markCNRiskAction(
        actionTicket: String,
        riskTicket: String,
        ephemeralSession: AccountSession
    ) async throws {
        let spec = try CNDirectAuthEndpoints.markRiskAction(actionTicket: actionTicket, riskTicket: riskTicket)
        _ = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
    }

    public func checkCNRiskVerified(
        actionTicket: String,
        ephemeralSession: AccountSession
    ) async throws -> PorteLoginOutput {
        let spec = try CNDirectAuthEndpoints.checkRiskVerified(actionTicket: actionTicket)
        let dto = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
        return try dto.toDomain(endpoint: spec.path)
    }

    // MARK: - SmartCaptcha（`verify_type == 1`）

    public func createSmartCaptcha(
        region: AccountRegion,
        ticket: String,
        ephemeralSession: AccountSession
    ) async throws -> ParsedAigisPayload {
        let spec: EndpointSpec<SmartCaptchaCreateDTO>
        switch region {
        case .cn:
            spec = try CNDirectAuthEndpoints.createSmartCaptcha(ticket: ticket)
        case .os:
            spec = try OSDirectAuthEndpoints.createSmartCaptcha(ticket: ticket)
        }
        let dto = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
        let syntheticOuter = "{\"session_id\":\"\(dto.sessionID)\",\"data\":\(jsonQuoted(dto.data))}"
        guard let parsed = parseAigisHeader(syntheticOuter) else {
            throw MiraError.decodingFailed(endpoint: spec.path, detail: "Malformed SmartCaptcha inner payload")
        }
        return parsed
    }

    public func checkSmartCaptcha(
        region: AccountRegion,
        ticket: String,
        rawResultJSON: String,
        ephemeralSession: AccountSession
    ) async throws {
        let spec: EndpointSpec<EmptyDTO>
        switch region {
        case .cn:
            spec = try CNDirectAuthEndpoints.checkSmartCaptcha(ticket: ticket, rawResultJSON: rawResultJSON)
        case .os:
            spec = try OSDirectAuthEndpoints.checkSmartCaptcha(ticket: ticket, rawResultJSON: rawResultJSON)
        }
        _ = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
    }

    // MARK: - ActionTicket Verifier（`verify_type == 2`）

    public func getActionTicketInfo(
        region: AccountRegion,
        actionType: String,
        actionTicket: String,
        ephemeralSession: AccountSession
    ) async throws -> ActionTicketVerificationInfo {
        let spec: EndpointSpec<ActionTicketInfoDTO>
        switch region {
        case .cn:
            spec = CNDirectAuthEndpoints.getActionTicketInfo(actionType: actionType, actionTicket: actionTicket)
        case .os:
            spec = try OSDirectAuthEndpoints.getActionTicketInfo(actionType: actionType, actionTicket: actionTicket)
        }
        let dto = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
        return dto.toDomain()
    }

    public func modifyActionTicketVerifyMethod(
        region: AccountRegion,
        actionType: String,
        actionTicket: String,
        verifyMethods: [Int],
        ephemeralSession: AccountSession
    ) async throws {
        let spec: EndpointSpec<EmptyDTO>
        switch region {
        case .cn:
            spec = try CNDirectAuthEndpoints.modifyActionTicketVerifyMethod(
                actionType: actionType,
                actionTicket: actionTicket,
                verifyMethods: verifyMethods
            )
        case .os:
            spec = try OSDirectAuthEndpoints.modifyActionTicketVerifyMethod(
                actionType: actionType,
                actionTicket: actionTicket,
                verifyMethods: verifyMethods
            )
        }
        _ = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
    }

    public func sendActionTicketCaptcha(
        region: AccountRegion,
        actionType: String,
        actionTicket: String,
        methodID: Int,
        ephemeralSession: AccountSession
    ) async throws {
        let isEmail = methodID == 2
        let spec: EndpointSpec<EmptyDTO>
        switch (region, isEmail) {
        case (.cn, true):
            spec = try CNDirectAuthEndpoints.createEmailCaptchaByActionTicket(
                actionType: actionType,
                actionTicket: actionTicket
            )
        case (.cn, false):
            spec = try CNDirectAuthEndpoints.createMobileCaptchaByActionTicket(
                actionType: actionType,
                actionTicket: actionTicket
            )
        case (.os, true):
            spec = try OSDirectAuthEndpoints.createEmailCaptchaByActionTicket(
                actionType: actionType,
                actionTicket: actionTicket
            )
        case (.os, false):
            spec = try OSDirectAuthEndpoints.createMobileCaptchaByActionTicket(
                actionType: actionType,
                actionTicket: actionTicket
            )
        }
        _ = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
    }

    public func verifyActionTicket(
        region: AccountRegion,
        actionType: String,
        actionTicket: String,
        code: String,
        methodID: Int,
        ephemeralSession: AccountSession
    ) async throws {
        let isEmail = methodID == 2
        let spec: EndpointSpec<EmptyDTO>
        switch region {
        case .cn:
            spec = try CNDirectAuthEndpoints.verifyActionTicketPartly(
                actionType: actionType,
                actionTicket: actionTicket,
                verifyMethod: methodID,
                mobileCaptcha: isEmail ? nil : code,
                emailCaptcha: isEmail ? code : nil
            )
        case .os:
            // OS 风控组件二验（verify_for_component）与官方 H5 一致调用 verifyActionTicketPartly。
            spec = try OSDirectAuthEndpoints.verifyActionTicketPartly(
                actionType: actionType,
                actionTicket: actionTicket,
                verifyMethod: methodID,
                mobileCaptcha: isEmail ? nil : code,
                emailCaptcha: isEmail ? code : nil
            )
        }
        _ = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession))
    }

    private func jsonQuoted(_ string: String) -> String {
        guard let data = try? JSONEncoder().encode(string) else {
            return "\"\""
        }
        return String(decoding: data, as: UTF8.self)
    }
}
