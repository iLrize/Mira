import Foundation
import MiraDomain
import MiraNetwork

/// 原神独立抽卡日志拉取器（`getGachaLog`，响应可含 `400` 角色祈愿-2 并归一化为 `.character`）。
public nonisolated final class GenshinGachaAPI: Sendable {
    private let pipeline: RequestPipeline

    public init(pipeline: RequestPipeline) {
        self.pipeline = pipeline
    }

    public func fetchPage(authKey: GachaAuthKey, pool: GenshinPool, endID: String) async throws -> [GenshinGachaRecord]
    {
        let spec = GachaEndpoints.genshinLogPage(authKey: authKey, pool: pool, endID: endID)
        let dto = try await pipeline.execute(spec, auth: .none)
        return dto.list.compactMap { item -> GenshinGachaRecord? in
            guard let resolvedPool = GenshinPool.from(rawGachaType: item.gachaType),
                let rankInt = Int(item.rankType),
                let rarity = GenshinRarity(rawValue: rankInt)
            else {
                return nil
            }
            return GenshinGachaRecord(
                uid: item.uid,
                recordID: item.id,
                rawGachaType: item.gachaType,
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
