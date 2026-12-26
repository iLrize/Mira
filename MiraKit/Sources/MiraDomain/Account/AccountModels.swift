import Foundation

/// 通行证大区，决定域名、RSA 公钥、DS 盐与设备指纹节点。
public enum AccountRegion: String, Sendable, Codable, CaseIterable, Hashable, Identifiable {
    case cn
    case os

    public var id: String { rawValue }
}

/// OS Porte 区域路由节点，由响应头 `x-rpc-ma_passport_region` 下发并持久化。
public enum PassportRegion: String, Sendable, Codable, CaseIterable, Hashable {
    case sg = "SG"
    case us = "US"
    case eu = "EU"
}

public enum RegionContext: Sendable, Codable, Hashable {
    case cn
    case os(passportRegion: PassportRegion)

    public var region: AccountRegion {
        switch self {
        case .cn: .cn
        case .os: .os
        }
    }

    public var osPassportRegion: PassportRegion? {
        switch self {
        case .cn: nil
        case .os(let passportRegion): passportRegion
        }
    }
}

/// 凭证能力分级，驱动各功能可用性与降级判断。
public enum CredentialTier: String, Sendable, Codable, Hashable {
    /// 持有 App 根凭证 `stoken`，支持单飞换票续期与全量原生接口。
    case fullSToken
    /// 仅持有网页态 Cookie，无自动续期能力，部分原生接口需降级处理。
    case webCookieOnly
}

/// 原始值对应 `x-rpc-client_type` 与设备指纹 `platform`（仅含 App 级平台，兼容 H5 且风控更低）。
public enum DevicePlatform: String, Sendable, Codable, CaseIterable, Hashable {
    case ios = "1"
    case android = "2"
}

/// 静态硬件模板；不含运行态 `device_id` / `device_fp`，避免多账号互相覆盖。
public struct DeviceTemplate: Sendable, Codable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    public let platform: DevicePlatform
    public let isPreset: Bool
    public var deviceName: String
    public var deviceModel: String
    public var sysVersion: String
    public var channel: String
    public var extFieldsOverrides: [String: String]

    public init(
        id: UUID = UUID(),
        name: String,
        platform: DevicePlatform,
        isPreset: Bool,
        deviceName: String,
        deviceModel: String,
        sysVersion: String,
        channel: String,
        extFieldsOverrides: [String: String] = [:]
    ) {
        self.id = id
        self.name = name
        self.platform = platform
        self.isPreset = isPreset
        self.deviceName = deviceName
        self.deviceModel = deviceModel
        self.sysVersion = sysVersion
        self.channel = channel
        self.extFieldsOverrides = extFieldsOverrides
    }
}

/// 设备指纹签发状态（13 位已签发 / 11 位失败回退 / 10 位初始占位）。
public enum DeviceFPStatus: Sendable, Equatable, Hashable {
    case issued(Date)
    case manualOverride
    case fallbackFailed
    case unissued
}

/// 单账号运行态设备标识与指纹；内嵌硬件快照以隔离模板后续修改，避免新机型配旧 `device_fp` 触发风控。
public struct AccountDeviceState: Sendable, Codable, Hashable {
    public var templateID: UUID
    public var platform: DevicePlatform
    public var deviceName: String
    public var deviceModel: String
    public var sysVersion: String
    public var channel: String
    /// Porte 账号域设备 ID（iOS 为 UUID，Android 为 16 位小写 hex）。
    public var porteDeviceID: String
    /// 社区与业务域设备 ID（36 位小写 UUID）。
    public var bbsDeviceID: String
    /// 设备指纹种子 ID（iOS 为 13–14 位 hex，Android 为 UUID v4）。
    public var seedID: String
    /// 13 位毫秒级时间戳字符串，与 `seedID` 长期配对复用不自动轮换。
    public var seedTime: String
    /// 初始 10 位数字、失败回退 11 位数字、签发成功 13 位小写 hex。
    public var deviceFP: String
    public var fpUpdatedAt: Date?
    /// 用户手工导入自定义 `device_id`/`device_fp` 时为 `true`，阻止自动签发覆盖。
    public var isManualOverride: Bool

    public var fpStatus: DeviceFPStatus {
        if isManualOverride {
            return .manualOverride
        }
        if let updatedAt = fpUpdatedAt, deviceFP.count == 13 {
            return .issued(updatedAt)
        }
        if deviceFP.count == 11 {
            return .fallbackFailed
        }
        return .unissued
    }

    public init(
        templateID: UUID,
        platform: DevicePlatform,
        deviceName: String,
        deviceModel: String,
        sysVersion: String,
        channel: String,
        porteDeviceID: String,
        bbsDeviceID: String,
        seedID: String,
        seedTime: String,
        deviceFP: String,
        fpUpdatedAt: Date? = nil,
        isManualOverride: Bool = false
    ) {
        self.templateID = templateID
        self.platform = platform
        self.deviceName = deviceName
        self.deviceModel = deviceModel
        self.sysVersion = sysVersion
        self.channel = channel
        self.porteDeviceID = porteDeviceID
        self.bbsDeviceID = bbsDeviceID
        self.seedID = seedID
        self.seedTime = seedTime
        self.deviceFP = deviceFP
        self.fpUpdatedAt = fpUpdatedAt
        self.isManualOverride = isManualOverride
    }
}

/// 通行证会话实体，按 `id` 分键持久化至共享 Keychain 以避免跨进程写覆盖。
public struct AccountSession: Sendable, Codable, Identifiable, Hashable {
    public let id: UUID
    public var regionContext: RegionContext
    /// 统一为字符串（抹平 CN 整型与 OS 字符串差异）。
    public let aid: String
    public let mid: String
    public var displayName: String
    /// 可选自定义备注，非空时优先展示；重登同账号保留。
    public var customAlias: String?
    public var credentialTier: CredentialTier
    public var stoken: String?
    public var ltokenV2: String?
    public var cookieTokenV2: String?
    public var cookieTokenUpdatedAt: Date?
    public var ltokenUpdatedAt: Date?
    public var deviceState: AccountDeviceState
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        regionContext: RegionContext,
        aid: String,
        mid: String,
        displayName: String,
        customAlias: String? = nil,
        credentialTier: CredentialTier,
        stoken: String? = nil,
        ltokenV2: String? = nil,
        cookieTokenV2: String? = nil,
        cookieTokenUpdatedAt: Date? = nil,
        ltokenUpdatedAt: Date? = nil,
        deviceState: AccountDeviceState,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.regionContext = regionContext
        self.aid = aid
        self.mid = mid
        self.displayName = displayName
        self.customAlias = customAlias
        self.credentialTier = credentialTier
        self.stoken = stoken
        self.ltokenV2 = ltokenV2
        self.cookieTokenV2 = cookieTokenV2
        self.cookieTokenUpdatedAt = cookieTokenUpdatedAt
        self.ltokenUpdatedAt = ltokenUpdatedAt
        self.deviceState = deviceState
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var region: AccountRegion {
        regionContext.region
    }

    public var effectiveDisplayName: String {
        let trimmed = customAlias?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? displayName : trimmed
    }
}

/// 登录方式描述符（对应视图契约 `AuthFlowPresenting` 位于 `MiraUI`）。
public struct AuthMethodDescriptor: Sendable, Identifiable, Hashable {
    public let id: String
    public let supportedRegions: Set<AccountRegion>

    public init(id: String, supportedRegions: Set<AccountRegion>) {
        self.id = id
        self.supportedRegions = supportedRegions
    }
}

/// 各登录通道的统一认证产出，交由 `FeatureAccounts` 落盘。
public struct AuthenticatedCredentials: Sendable, Hashable {
    public let regionContext: RegionContext
    public let aid: String
    public let mid: String
    public let displayName: String
    public let credentialTier: CredentialTier
    public let stoken: String?
    public let ltokenV2: String?
    public let cookieTokenV2: String?
    /// 登录/二验过程使用的设备态须原样落盘，重新生成 `device_id` 会作废新设备信任。
    public let usedDeviceState: AccountDeviceState?

    public init(
        regionContext: RegionContext,
        aid: String,
        mid: String,
        displayName: String,
        credentialTier: CredentialTier,
        stoken: String? = nil,
        ltokenV2: String? = nil,
        cookieTokenV2: String? = nil,
        usedDeviceState: AccountDeviceState? = nil
    ) {
        self.regionContext = regionContext
        self.aid = aid
        self.mid = mid
        self.displayName = displayName
        self.credentialTier = credentialTier
        self.stoken = stoken
        self.ltokenV2 = ltokenV2
        self.cookieTokenV2 = cookieTokenV2
        self.usedDeviceState = usedDeviceState
    }
}
