import Foundation
import MiraDomain
import MiraNetwork

/// 绝区零独立抽卡日志拉取器：额外附带 `real_gacha_type`，稀有度按 `"2"`(B)/`"3"`(A)/`"4"`(S) 解码。
public nonisolated final class ZZZGachaAPI: Sendable {
    private let pipeline: RequestPipeline

    public init(pipeline: RequestPipeline) {
        self.pipeline = pipeline
    }

    public func fetchPage(authKey: GachaAuthKey, pool: ZZZPool, endID: String) async throws -> [ZZZGachaRecord] {
        let spec = GachaEndpoints.zzzLogPage(authKey: authKey, pool: pool, endID: endID)
        let dto = try await pipeline.execute(spec, auth: .none)
        return dto.list.compactMap { item -> ZZZGachaRecord? in
            guard let resolvedPool = ZZZPool(rawValue: item.gachaType),
                let rankInt = Int(item.rankType),
                let rank = ZZZRank(rawValue: rankInt)
            else {
                return nil
            }
            return ZZZGachaRecord(
                uid: item.uid,
                recordID: item.id,
                gachaID: item.gachaID ?? "",
                pool: resolvedPool,
                itemID: item.itemID,
                name: item.name,
                itemType: item.itemType,
                rank: rank,
                count: Int(item.count) ?? 1,
                time: item.time,
                lang: item.lang
            )
        }
    }
}
