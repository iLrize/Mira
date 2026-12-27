import Foundation
import MiraDomain

/// 绝区零独立抽卡表仓库（`nap_gacha_items`，`rank_type` 按 2/3/4 存取）。
public final class GRDBZZZGachaStore: ZZZGachaStoring, Sendable {
    private let adapter: GRDBGachaTableAdapter<ZZZGachaRow, ZZZGachaRecord>

    public init(database: MiraDatabase) {
        self.adapter = GRDBGachaTableAdapter(
            database: database,
            game: .zzz,
            tableName: "nap_gacha_items",
            poolColumn: "gacha_type",
            makeRow: ZZZGachaRow.init(record:),
            toDomain: { $0.toDomain() }
        )
    }

    public func profiles() async throws -> [GachaProfile] {
        try await adapter.profiles()
    }

    public func upsertProfile(_ profile: GachaProfile) async throws {
        try await adapter.upsertProfile(profile)
    }

    public func latestRecordID(uid: String, pool: ZZZPool) async throws -> String? {
        try await adapter.latestRecordID(uid: uid, poolRawValue: pool.rawValue)
    }

    public func insertRecords(_ records: [ZZZGachaRecord]) async throws -> Int {
        try await adapter.insertRecords(records)
    }

    public func fetchRecords(uid: String, pool: ZZZPool) async throws -> [ZZZGachaRecord] {
        try await adapter.fetchRecords(uid: uid, poolRawValue: pool.rawValue)
    }

    public func fetchAllRecords(uid: String) async throws -> [ZZZGachaRecord] {
        try await adapter.fetchAllRecords(uid: uid)
    }

    public func deleteProfile(uid: String) async throws {
        try await adapter.deleteProfile(uid: uid)
    }
}
