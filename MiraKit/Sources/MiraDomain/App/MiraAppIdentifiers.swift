import Foundation

/// 全仓共享的系统级标识符单一事实来源（App Group、Keychain Service 与 OSLog Subsystem）。
public enum MiraAppIdentifiers {
    public static let appGroupID = "group.site.lrize.mira"
    public static let keychainService = "site.lrize.mira"
    public static let logSubsystem = "site.lrize.mira"
}
