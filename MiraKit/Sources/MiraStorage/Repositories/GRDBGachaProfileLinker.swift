import Foundation
import GRDB
import MiraDomain

/// 维护通行证账号与抽卡档案的松耦合关联，确保删除账号绝不丢失本地抽卡历史。
public final class GRDBGachaProfileLinker: GachaProfileLinking, Sendable {
    private let database: MiraDatabase

    public init(database: MiraDatabase) {
        self.database = database
    }

    public func detachAccount(accountID: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(
                sql: "UPDATE gacha_profiles SET account_id = NULL WHERE account_id = ?",
                arguments: [accountID.uuidString]
            )
        }
    }

    public func relinkAccount(accountID: UUID, roles: [GameRole]) async throws {
        guard !roles.isEmpty else {
            return
        }
        try await database.writer.write { db in
            for role in roles {
                try db.execute(
                    sql: """
                        UPDATE gacha_profiles
                        SET account_id = ?, region_code = CASE WHEN region_code = '' THEN ? ELSE region_code END,
                            nickname = CASE WHEN nickname = '' THEN ? ELSE nickname END
                        WHERE game_id = ? AND uid = ?
                        """,
                    arguments: [
                        accountID.uuidString,
                        role.regionCode,
                        role.nickname,
                        role.game.rawValue,
                        role.uid,
                    ]
                )
            }
        }
    }
}
