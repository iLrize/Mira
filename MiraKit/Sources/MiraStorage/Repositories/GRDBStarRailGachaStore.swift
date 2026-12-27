import Foundation
import MiraDomain

public final class GRDBStarRailGachaStore: StarRailGachaStoring, Sendable {
    private let adapter: GRDBGachaTableAdapter<StarRailGachaRow, StarRailGachaRecord>

    public init(database: MiraDatabase) {
        self.adapter = GRDBGachaTableAdapter(
            database: database,
            game: .starRail,
            tableName: "hkrpg_gacha_items",
            poolColumn: "gacha_type",
            makeRow: StarRailGachaRow.init(record:),
            toDomain: { $0.toDomain() }
        )
    }

    public func profiles() async throws -> [GachaProfile] {
        try await adapter.profiles()
    }

    public func upsertProfile(_ profile: GachaProfile) async throws {
        try await adapter.upsertProfile(profile)
    }

    public func latestRecordID(uid: String, pool: StarRailPool) async throws -> String? {
        try await adapter.latestRecordID(uid: uid, poolRawValue: pool.rawValue)
    }

    public func insertRecords(_ records: [StarRailGachaRecord]) async throws -> Int {
        try await adapter.insertRecords(records)
    }

    public func fetchRecords(uid: String, pool: StarRailPool) async throws -> [StarRailGachaRecord] {
        try await adapter.fetchRecords(uid: uid, poolRawValue: pool.rawValue)
    }

    public func fetchAllRecords(uid: String) async throws -> [StarRailGachaRecord] {
        try await adapter.fetchAllRecords(uid: uid)
    }

    public func deleteProfile(uid: String) async throws {
        try await adapter.deleteProfile(uid: uid)
    }
}
