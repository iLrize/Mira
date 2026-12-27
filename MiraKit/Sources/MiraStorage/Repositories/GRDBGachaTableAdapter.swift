import Foundation
import GRDB
import MiraDomain

/// 抽卡分表通用 GRDB 读写适配器，按 `(length(record_id), record_id)` 数值排序并去重写入。
struct GRDBGachaTableAdapter<Row: FetchableRecord & PersistableRecord & Sendable, DomainRecord: Sendable>: Sendable {
    let database: MiraDatabase
    let game: GameID
    let tableName: String
    let poolColumn: String
    let makeRow: @Sendable (DomainRecord) -> Row
    let toDomain: @Sendable (Row) -> DomainRecord?

    func profiles() async throws -> [GachaProfile] {
        try await database.writer.read { db in
            let rows = try GachaProfileRow.fetchAll(
                db,
                sql: "SELECT * FROM gacha_profiles WHERE game_id = ? ORDER BY uid ASC",
                arguments: [game.rawValue]
            )
            return rows.compactMap { $0.toDomain() }
        }
    }

    func upsertProfile(_ profile: GachaProfile) async throws {
        let row = GachaProfileRow(profile: profile)
        try await database.writer.write { db in
            try row.save(db)
        }
    }

    func latestRecordID(uid: String, poolRawValue: String) async throws -> String? {
        try await database.writer.read { db in
            try String.fetchOne(
                db,
                sql: """
                    SELECT record_id FROM \(tableName)
                    WHERE uid = ? AND \(poolColumn) = ?
                    ORDER BY length(record_id) DESC, record_id DESC
                    LIMIT 1
                    """,
                arguments: [uid, poolRawValue]
            )
        }
    }

    func insertRecords(_ records: [DomainRecord]) async throws -> Int {
        guard !records.isEmpty else { return 0 }
        return try await database.writer.write { db in
            let beforeCount = db.totalChangesCount
            for record in records {
                try makeRow(record).insert(db, onConflict: .ignore)
            }
            return db.totalChangesCount - beforeCount
        }
    }

    func fetchRecords(uid: String, poolRawValue: String) async throws -> [DomainRecord] {
        try await database.writer.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT * FROM \(tableName)
                    WHERE uid = ? AND \(poolColumn) = ?
                    ORDER BY length(record_id) ASC, record_id ASC
                    """,
                arguments: [uid, poolRawValue]
            )
            return rows.compactMap(toDomain)
        }
    }

    func fetchAllRecords(uid: String) async throws -> [DomainRecord] {
        try await database.writer.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT * FROM \(tableName)
                    WHERE uid = ?
                    ORDER BY length(record_id) ASC, record_id ASC
                    """,
                arguments: [uid]
            )
            return rows.compactMap(toDomain)
        }
    }

    func deleteProfile(uid: String) async throws {
        try await database.writer.write { db in
            try db.execute(sql: "DELETE FROM \(tableName) WHERE uid = ?", arguments: [uid])
            try db.execute(
                sql: "DELETE FROM gacha_profiles WHERE game_id = ? AND uid = ?",
                arguments: [game.rawValue, uid]
            )
        }
    }
}
