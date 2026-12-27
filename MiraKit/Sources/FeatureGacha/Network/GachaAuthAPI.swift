import Foundation
import MiraDomain
import MiraNetwork

/// 抽卡授权 Key 签发服务（CN `genAuthKey` / OS `genAuthKey` 与网页降级 `genAuthKeyByCookieToken`）。
public nonisolated final class GachaAuthAPI: Sendable {
    private let pipeline: RequestPipeline
    private let sessionStore: any SessionStoring

    public init(pipeline: RequestPipeline, sessionStore: any SessionStoring) {
        self.pipeline = pipeline
        self.sessionStore = sessionStore
    }

    public func fetchAuthKey(accountID: UUID, role: GameRole) async throws -> GachaAuthKey {
        guard let session = try await sessionStore.session(id: accountID) else {
            throw MiraError.sessionExpired(accountID: accountID)
        }

        let spec: EndpointSpec<GenAuthKeyResponseDTO>
        switch (session.region, session.credentialTier) {
        case (.cn, .fullSToken):
            spec = try GachaEndpoints.cnGenAuthKey(role: role)
        case (.cn, .webCookieOnly):
            // CN 网页态无 genAuthKey 降级端点，阻断并引导粘贴链接或扫码升级。
            throw MiraError.gachaAuthKeyInvalid
        case (.os, .fullSToken):
            spec = try GachaEndpoints.osGenAuthKeyBySToken(role: role)
        case (.os, .webCookieOnly):
            spec = try GachaEndpoints.osGenAuthKeyByCookieToken(role: role)
        }

        let dto = try await pipeline.execute(spec, auth: .account(accountID))
        return GachaAuthKey(
            game: role.game,
            region: session.region,
            gameBiz: role.gameBiz,
            regionCode: role.regionCode,
            authKey: dto.authkey,
            authKeyVersion: dto.authkeyVer,
            signType: dto.signType,
            lang: MiHoYoAPILang.apiLang(for: session.region)
        )
    }
}
