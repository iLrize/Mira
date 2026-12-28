import Foundation
import OSLog

/// `OSLog` 结构化日志入口（英文输出，禁止明文记录凭证、Cookie、authkey 与密码）。
public enum MiraLog {
    public static let subsystem = MiraAppIdentifiers.logSubsystem

    public static let network = Logger(subsystem: subsystem, category: "network")
    public static let auth = Logger(subsystem: subsystem, category: "auth")
    public static let risk = Logger(subsystem: subsystem, category: "risk")
    public static let storage = Logger(subsystem: subsystem, category: "storage")
    public static let checkin = Logger(subsystem: subsystem, category: "checkin")
    public static let gacha = Logger(subsystem: subsystem, category: "gacha")
    public static let ledger = Logger(subsystem: subsystem, category: "ledger")
    public static let notes = Logger(subsystem: subsystem, category: "notes")
    public static let intents = Logger(subsystem: subsystem, category: "intents")
    public static let ui = Logger(subsystem: subsystem, category: "ui")
    public static let demo = Logger(subsystem: subsystem, category: "demo")

    /// 截取内部随机 UUID 前 8 位用于日志串联，既可定位同一账号链路又不暴露真实通行证 ID。
    public static func shortID(_ uuid: UUID) -> String {
        String(uuid.uuidString.prefix(8))
    }
}
