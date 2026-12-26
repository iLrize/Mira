import Foundation
import MiraDomain

/// Porte 会话验活与 CN 扫码登录服务。
public final class PorteSessionAPI: Sendable {
    private let pipeline: RequestPipeline

    public init(pipeline: RequestPipeline) {
        self.pipeline = pipeline
    }

    public func resolvedOSPassportRegion(for ephemeralSession: AccountSession) -> PassportRegion {
        pipeline.executor.resolvedEphemeralOSRegion(for: ephemeralSession.deviceState.porteDeviceID)
            ?? ephemeralSession.regionContext.osPassportRegion
            ?? .sg
    }

    /// 网页登录与手动导入凭证验活（强制 `allowAutoRefresh = false`）。
    public func verifyWebCookie(session: AccountSession) async throws -> PorteUserInfo {
        let hasCookieToken = !(session.cookieTokenV2 ?? "").isEmpty
        let hasLtoken = !(session.ltokenV2 ?? "").isEmpty
        guard hasCookieToken || hasLtoken else {
            throw MiraError.invalidCredentialFormat
        }

        let spec: EndpointSpec<PorteVerifyWrapperDTO>
        switch (session.region, hasCookieToken) {
        case (.cn, true):
            spec = CNPorteEndpoints.verifyCookieToken()
        case (.cn, false):
            spec = CNPorteEndpoints.verifyLtoken()
        case (.os, true):
            spec = OSPorteEndpoints.verifyCookieToken()
        case (.os, false):
            spec = OSPorteEndpoints.verifyLtoken()
        }
        return try await pipeline.execute(spec, auth: .ephemeral(session)).userInfo.toDomain()
    }

    public func verifySToken(session: AccountSession) async throws -> PorteUserInfo {
        guard let stoken = session.stoken, !stoken.isEmpty else {
            throw MiraError.invalidCredentialFormat
        }
        let spec: EndpointSpec<PorteVerifyWrapperDTO>
        switch session.region {
        case .cn:
            spec = try CNPorteEndpoints.verifySToken(mid: session.mid, token: stoken, refresh: false)
        case .os:
            spec = OSPorteEndpoints.verifySToken()
        }
        return try await pipeline.execute(spec, auth: .ephemeral(session)).userInfo.toDomain()
    }

    public func createCNQRLogin(ephemeralSession: AccountSession) async throws -> QRLoginTicket {
        let dto = try await pipeline.execute(CNPorteEndpoints.createQRLogin(), auth: .ephemeral(ephemeralSession))
        return QRLoginTicket(
            url: dto.url,
            ticket: dto.ticket,
            expiresAt: QRLoginTicket.resolveExpirationDate(from: dto.url)
        )
    }

    public func queryCNQRLoginStatus(
        ticket: String,
        ephemeralSession: AccountSession
    ) async throws -> QRLoginPollState {
        let spec = try CNPorteEndpoints.queryQRLoginStatus(ticket: ticket)
        let dto = try await pipeline.execute(spec, auth: .ephemeral(ephemeralSession), maxRetries: 0)
        switch dto.status {
        case "Scanned":
            return .scanned
        case "Confirmed":
            guard let token = dto.tokens?.first(where: { $0.tokenType == 1 })?.token,
                let userInfo = dto.userInfo?.toDomain()
            else {
                throw MiraError.decodingFailed(
                    endpoint: spec.path,
                    detail: "Missing stoken or user_info in Confirmed QR response"
                )
            }
            return .confirmed(stoken: token, userInfo: userInfo)
        default:
            return .created
        }
    }
}
