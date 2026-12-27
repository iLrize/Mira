import Foundation
import GRDB
import MiraDomain

public final class GRDBCheckinLogStore: CheckinLogStoring, Sendable {
    private let database: MiraDatabase

    public init(database: MiraDatabase) {
        self.database = database
    }

    public func insert(_ log: CheckinLog) async throws {
        let row = CheckinLogRow(log: log)
        try await database.writer.write { db in
            try row.insert(db)
        }
    }

    public func recentLogs(limit: Int) async throws -> [CheckinLog] {
        try await database.writer.read { db in
            let rows = try CheckinLogRow.fetchAll(
                db,
                sql: "SELECT * FROM checkin_logs ORDER BY executed_at DESC LIMIT ?",
                arguments: [limit]
            )
            return rows.compactMap { $0.toDomain() }
        }
    }

    public func deleteLogs(accountID: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(
                sql: "DELETE FROM checkin_logs WHERE account_id = ?",
                arguments: [accountID.uuidString]
            )
        }
    }
}
