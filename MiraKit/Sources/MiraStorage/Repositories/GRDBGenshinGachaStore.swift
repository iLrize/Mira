import Foundation
import MiraDomain

/// 原神独立抽卡表仓库（`hk4e_gacha_items`，按 `uigf_gacha_type` 合并 301/400）。
public final class GRDBGenshinGachaStore: GenshinGachaStoring, Sendable {
    private let adapter: GRDBGachaTableAdapter<GenshinGachaRow, GenshinGachaRecord>

    public init(database: MiraDatabase) {
        self.adapter = GRDBGachaTableAdapter(
            database: database,
            game: .genshin,
            tableName: "hk4e_gacha_items",
            poolColumn: "uigf_gacha_type",
            makeRow: GenshinGachaRow.init(record:),
            toDomain: { $0.toDomain() }
        )
    }

    public func profiles() async throws -> [GachaProfile] {
        try await adapter.profiles()
    }

    public func upsertProfile(_ profile: GachaProfile) async throws {
        try await adapter.upsertProfile(profile)
    }

    public func latestRecordID(uid: String, pool: GenshinPool) async throws -> String? {
        try await adapter.latestRecordID(uid: uid, poolRawValue: pool.rawValue)
    }

    public func insertRecords(_ records: [GenshinGachaRecord]) async throws -> Int {
        try await adapter.insertRecords(records)
    }

    public func fetchRecords(uid: String, pool: GenshinPool) async throws -> [GenshinGachaRecord] {
        try await adapter.fetchRecords(uid: uid, poolRawValue: pool.rawValue)
    }

    public func fetchAllRecords(uid: String) async throws -> [GenshinGachaRecord] {
        try await adapter.fetchAllRecords(uid: uid)
    }

    public func deleteProfile(uid: String) async throws {
        try await adapter.deleteProfile(uid: uid)
    }
}
