import Foundation
import MiraDomain
import MiraNetwork

/// CN 三游戏资源月报网络服务。
public nonisolated final class LedgerAPI: LedgerServing, Sendable {
    private let pipeline: RequestPipeline

    public init(pipeline: RequestPipeline) {
        self.pipeline = pipeline
    }

    public func fetchMonthSummary(role: GameRole, month: String?) async throws -> LedgerMonthSummary {
        guard GameManifest.supportsLedger(game: role.game, in: role.accountRegion) else {
            throw MiraError.noGameRole
        }

        let monthParam = month ?? ""
        MiraLog.ledger.info(
            "Fetching monthly ledger game=\(role.game.rawValue, privacy: .public) month=\(monthParam, privacy: .public)"
        )

        switch role.game {
        case .genshin:
            let dto = try await pipeline.execute(
                LedgerEndpoints.genshinMonthInfo(uid: role.uid, region: role.regionCode, month: monthParam),
                auth: .account(role.accountID)
            )
            return dto.toDomain(role: role)

        case .starRail:
            let dto = try await pipeline.execute(
                LedgerEndpoints.starRailMonthInfo(uid: role.uid, region: role.regionCode, month: monthParam),
                auth: .account(role.accountID)
            )
            return dto.toDomain(role: role)

        case .zzz:
            let dto = try await pipeline.execute(
                LedgerEndpoints.zzzMonthInfo(uid: role.uid, region: role.regionCode, month: monthParam),
                auth: .account(role.accountID)
            )
            return dto.toDomain(role: role)

        default:
            throw MiraError.noGameRole
        }
    }

    public func fetchMonthDetail(
        role: GameRole,
        month: String,
        currencyType: LedgerCurrencyType,
        page: Int,
        pageSize: Int
    ) async throws -> LedgerDetailPage {
        guard GameManifest.supportsLedger(game: role.game, in: role.accountRegion) else {
            throw MiraError.noGameRole
        }

        switch role.game {
        case .genshin:
            let dto = try await pipeline.execute(
                LedgerEndpoints.genshinMonthDetail(
                    uid: role.uid,
                    region: role.regionCode,
                    month: month,
                    currencyType: currencyType,
                    page: page,
                    pageSize: pageSize
                ),
                auth: .account(role.accountID)
            )
            return dto.toDomain(page: page, pageSize: pageSize)

        case .starRail:
            let dto = try await pipeline.execute(
                LedgerEndpoints.starRailMonthDetail(
                    uid: role.uid,
                    region: role.regionCode,
                    month: month,
                    currencyType: currencyType,
                    page: page,
                    pageSize: pageSize
                ),
                auth: .account(role.accountID)
            )
            return dto.toDomain(page: page, pageSize: pageSize)

        case .zzz:
            let dto = try await pipeline.execute(
                LedgerEndpoints.zzzMonthDetail(
                    uid: role.uid,
                    region: role.regionCode,
                    month: month,
                    currencyType: currencyType,
                    page: page,
                    pageSize: pageSize
                ),
                auth: .account(role.accountID)
            )
            return dto.toDomain(page: page, pageSize: pageSize)

        default:
            throw MiraError.noGameRole
        }
    }
}
