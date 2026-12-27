import Foundation
import GRDB
import MiraDomain

/// GRDB 7 数据库入口：生产走 App Group `DatabasePool`（WAL + 5s 锁超时），测试走内存 `DatabaseQueue`。
public final class MiraDatabase: Sendable {
    public static let appGroupID = MiraAppIdentifiers.appGroupID

    public let writer: any DatabaseWriter

    private init(writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    public static func openShared(
        appGroupID: String = MiraDatabase.appGroupID,
        fileManager: FileManager = .default
    ) throws -> MiraDatabase {
        guard let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            MiraLog.storage.fault("App Group container unavailable: group=\(appGroupID, privacy: .public)")
            throw MiraError.storageUnavailable(detail: "App Group container \(appGroupID) unavailable")
        }
        let directoryURL = containerURL.appendingPathComponent("Library/Application Support/Mira", isDirectory: true)
        do {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let databaseURL = directoryURL.appendingPathComponent("mira.sqlite")
            var config = Configuration()
            // 跨进程（主 App 与小组件）并发写入时平稳等待，避免 SQLITE_BUSY。
            config.busyMode = .timeout(5.0)
            config.foreignKeysEnabled = true
            let pool = try DatabasePool(path: databaseURL.path, configuration: config)
            return try MiraDatabase(writer: pool)
        } catch let error as MiraError {
            throw error
        } catch {
            MiraLog.storage.fault("Failed to open GRDB DatabasePool: \(error.localizedDescription, privacy: .public)")
            throw MiraError.storageUnavailable(detail: error.localizedDescription)
        }
    }

    public static func open(atPath path: String) throws -> MiraDatabase {
        var config = Configuration()
        config.busyMode = .timeout(5.0)
        config.foreignKeysEnabled = true
        let pool = try DatabasePool(path: path, configuration: config)
        return try MiraDatabase(writer: pool)
    }

    public static func inMemory() throws -> MiraDatabase {
        var config = Configuration()
        config.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: config)
        return try MiraDatabase(writer: queue)
    }

    /// 不可变迁移序列：已发布的迁移严禁修改，后续版本只允许追加新迁移步骤。
    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_initial") { db in
            try db.execute(
                sql: """
                    CREATE TABLE checkin_logs (
                        id                 TEXT PRIMARY KEY,
                        account_id         TEXT NOT NULL,
                        game_id            TEXT NOT NULL,
                        role_uid           TEXT,
                        role_nickname      TEXT,
                        action_type        TEXT NOT NULL,
                        status             TEXT NOT NULL,
                        error_code         TEXT,
                        server_retcode     INTEGER,
                        raw_server_message TEXT,
                        executed_at        REAL NOT NULL
                    );
                    CREATE INDEX idx_checkin_logs_time ON checkin_logs (executed_at DESC);
                    """
            )

            try db.execute(
                sql: """
                    CREATE TABLE cached_game_roles (
                        account_id       TEXT NOT NULL,
                        account_region   TEXT NOT NULL,
                        game_id          TEXT NOT NULL,
                        game_biz         TEXT NOT NULL,
                        region_code      TEXT NOT NULL,
                        region_name      TEXT NOT NULL,
                        uid              TEXT NOT NULL,
                        nickname         TEXT NOT NULL,
                        level            INTEGER NOT NULL,
                        is_chosen        INTEGER NOT NULL DEFAULT 0,
                        is_official      INTEGER NOT NULL DEFAULT 1,
                        updated_at       REAL NOT NULL,
                        PRIMARY KEY (account_id, game_id, region_code, uid)
                    );
                    """
            )
        }

        return migrator
    }
}
