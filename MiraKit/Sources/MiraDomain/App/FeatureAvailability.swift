import Foundation

/// 通用功能可用性状态枚举，具体降级原因类型由各 Feature 定义。
public enum FeatureAvailability<Reason: Sendable & Hashable>: Sendable, Equatable, Hashable {
    case available
    /// 功能仍可通过备选通道（如粘贴链接 / 导入记录文件）使用。
    case degraded(reason: Reason, canUpgradeByQR: Bool)
    /// 功能强依赖完整授权，当前登录方式下不可用。
    case unavailable(reason: Reason, canUpgradeByQR: Bool)
}
