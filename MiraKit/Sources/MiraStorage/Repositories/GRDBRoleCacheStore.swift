import Foundation
import GRDB
import MiraDomain

public final class GRDBRoleCacheStore: RoleCacheStoring, Sendable {
    private let database: MiraDatabase

    public init(database: MiraDatabase) {
        self.database = database
    }

    public func roles(accountID: UUID) async throws -> [GameRole] {
        try await database.writer.read { db in
            let rows = try GameRoleRow.fetchAll(
                db,
                sql: "SELECT * FROM cached_game_roles WHERE account_id = ? ORDER BY game_id ASC, uid ASC",
                arguments: [accountID.uuidString]
            )
            return rows.compactMap { $0.toDomain() }
        }
    }

    public func allRoles() async throws -> [GameRole] {
        try await database.writer.read { db in
            let rows = try GameRoleRow.fetchAll(
                db,
                sql: "SELECT * FROM cached_game_roles ORDER BY account_id ASC, game_id ASC, uid ASC"
            )
            return rows.compactMap { $0.toDomain() }
        }
    }

    public func replaceRoles(accountID: UUID, roles: [GameRole]) async throws {
        let now = Date()
        try await database.writer.write { db in
            try db.execute(
                sql: "DELETE FROM cached_game_roles WHERE account_id = ?",
                arguments: [accountID.uuidString]
            )
            for role in roles {
                let row = GameRoleRow(role: role, updatedAt: now)
                try row.insert(db)
            }
        }
    }

    public func deleteRoles(accountID: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(
                sql: "DELETE FROM cached_game_roles WHERE account_id = ?",
                arguments: [accountID.uuidString]
            )
        }
    }
}
