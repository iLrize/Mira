import Foundation
import MiraDomain

/// 共享的纯机械抽卡同步原语：数字 ID 精确比较、400ms 节流、单页落库与增量早停。
/// 不包含任何游戏特定模型或保底语义。
public nonisolated enum GachaPaginationRunner {
    /// 先比位数再按 ASCII 字典序比较官方 19 位数字 ID，避免 `"9" > "10"` 错位及 `Int64` 溢出。
    public static func compareNumericRecordID(_ lhs: String, _ rhs: String) -> ComparisonResult {
        if lhs.count != rhs.count {
            return lhs.count < rhs.count ? .orderedAscending : .orderedDescending
        }
        return lhs.compare(rhs, options: .literal)
    }

    public static func syncPool<Record: Sendable>(
        poolCode: String,
        localLatestID: String?,
        forceFullSync: Bool = false,
        pageDelayMs: Int = 400,
        recordID: (Record) -> String,
        fetchPage: (_ endID: String) async throws -> [Record],
        persistPage: (_ newRecords: [Record]) async throws -> Int,
        onProgress: (@Sendable (GachaSyncProgress) async -> Void)? = nil
    ) async throws -> GachaSyncResult {
        var endID = "0"
        var page = 1
        var totalFetched = 0
        var bufferedNovel: [Record] = []

        while true {
            try Task.checkCancellation()
            let items = try await fetchPage(endID)
            guard !items.isEmpty else {
                break
            }
            totalFetched += items.count

            var hitExistingBoundary = false
            for item in items {
                let id = recordID(item)
                if let localLatestID, compareNumericRecordID(id, localLatestID) != .orderedDescending {
                    hitExistingBoundary = true
                    if !forceFullSync {
                        continue
                    }
                }
                bufferedNovel.append(item)
            }

            await onProgress?(
                GachaSyncProgress(
                    poolCode: poolCode,
                    page: page,
                    fetchedCount: totalFetched,
                    newlyAddedCount: bufferedNovel.count
                )
            )

            if hitExistingBoundary && !forceFullSync {
                break
            }
            guard let lastItem = items.last else {
                break
            }
            let nextEndID = recordID(lastItem)
            if nextEndID == endID {
                break
            }
            endID = nextEndID
            page += 1

            if pageDelayMs > 0 {
                try await Task.sleep(for: .milliseconds(pageDelayMs))
            }
        }

        // 官方接口按「从新到旧」分页，必须确认抵达 localLatestID 边界或池尾后才一次性原子落库；
        // 若按页提前写库，一旦中途取消或断网会把最新 ID 推进跨过未拉取区间，导致下次增量早停形成永久断层。
        try Task.checkCancellation()
        let totalAdded = bufferedNovel.isEmpty ? 0 : try await persistPage(bufferedNovel)
        return GachaSyncResult(totalFetched: totalFetched, newlyAdded: totalAdded)
    }
}
