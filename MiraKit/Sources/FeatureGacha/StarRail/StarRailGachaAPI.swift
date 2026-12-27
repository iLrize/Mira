import Foundation
import MiraDomain
import MiraNetwork

/// 崩坏：星穹铁道独立抽卡日志拉取器：常规池走 `getGachaLog`，3.4+ 联动池 `21`/`22` 走 `getLdGachaLog`。
public nonisolated final class StarRailGachaAPI: Sendable {
    private let pipeline: RequestPipeline

    public init(pipeline: RequestPipeline) {
        self.pipeline = pipeline
    }

    public func fetchPage(
        authKey: GachaAuthKey,
        pool: StarRailPool,
        endID: String
    ) async throws -> [StarRailGachaRecord] {
        let spec = GachaEndpoints.starRailLogPage(authKey: authKey, pool: pool, endID: endID)
        let dto = try await pipeline.execute(spec, auth: .none)
        return dto.list.compactMap { item -> StarRailGachaRecord? in
            guard let resolvedPool = StarRailPool(rawValue: item.gachaType),
                let rankInt = Int(item.rankType),
                let rarity = StarRailRarity(rawValue: rankInt)
            else {
                return nil
            }
            return StarRailGachaRecord(
                uid: item.uid,
                recordID: item.id,
                gachaID: item.gachaID ?? "",
                pool: resolvedPool,
                itemID: item.itemID,
                name: item.name,
                itemType: item.itemType,
                rarity: rarity,
                count: Int(item.count) ?? 1,
                time: item.time,
                lang: item.lang
            )
        }
    }
}
