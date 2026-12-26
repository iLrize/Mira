import Foundation
import MiraDomain

public final class BindingAPI: BindingServing, Sendable {
    private let pipeline: RequestPipeline
    private let sessionStore: any SessionStoring

    public init(pipeline: RequestPipeline, sessionStore: any SessionStoring) {
        self.pipeline = pipeline
        self.sessionStore = sessionStore
    }

    public func fetchRoles(accountID: UUID) async throws -> [GameRole] {
        guard let session = try await sessionStore.session(id: accountID) else {
            throw MiraError.sessionExpired(accountID: accountID)
        }
        return try await fetch(session: session, auth: .account(accountID))
    }

    public func fetchRoles(ephemeralSession: AccountSession) async throws -> [GameRole] {
        try await fetch(session: ephemeralSession, auth: .ephemeral(ephemeralSession))
    }

    private func fetch(session: AccountSession, auth: RequestAuthContext) async throws -> [GameRole] {
        let spec: EndpointSpec<GameRoleListDTO>
        switch (session.region, session.credentialTier) {
        case (.cn, .fullSToken):
            spec = BindingEndpoints.cnRolesBySToken()
        case (.cn, .webCookieOnly):
            spec = BindingEndpoints.cnRolesByCookie()
        case (.os, .fullSToken):
            spec = BindingEndpoints.osRolesBySToken()
        case (.os, .webCookieOnly):
            spec = BindingEndpoints.osRolesByLtoken()
        }

        let dto = try await pipeline.execute(spec, auth: auth)
        return dto.list.compactMap { item -> GameRole? in
            guard let mapped = GameID.from(gameBiz: item.gameBiz) else {
                return nil
            }
            return GameRole(
                accountID: session.id,
                accountRegion: session.region,
                game: mapped.game,
                gameBiz: item.gameBiz,
                regionCode: item.region,
                regionName: item.regionName,
                uid: item.gameUID,
                nickname: item.nickname,
                level: item.level,
                isChosen: item.isChosen,
                isOfficial: item.isOfficial
            )
        }
    }
}
