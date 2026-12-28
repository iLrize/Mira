import Foundation
import MiraDomain

public enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
}

/// 请求 Profile，决定默认鉴权、请求头与 DS 签名策略。
public enum RequestProfile: Sendable, Hashable {
    case deviceFP
    case porte
    case appNative
    case h5Record
    case checkin
    case operation
}

/// 逻辑主机标识，由 `CoreTransportExecutor` 按区服与 OS `passportRegion` 统一解析为真实 URL。
public enum EndpointHost: Sendable, Hashable {
    case passport
    case bbs
    case takumi
    case takumiRecord
    case hk4eAPI
    case checkin
    case accountOS
    case osTakumiLegacy
    case operation(GameID)

    public func baseURL(for region: AccountRegion, osPassportRegion: PassportRegion? = nil) -> String {
        switch (self, region) {
        case (.passport, .cn):
            return "https://passport-api.mihoyo.com"
        case (.passport, .os):
            switch osPassportRegion ?? .sg {
            case .sg: return "https://passport-api-sg.hoyoverse.com"
            case .us: return "https://passport-api-us.hoyoverse.com"
            case .eu: return "https://passport-api-eu.hoyoverse.com"
            }
        case (.bbs, .cn):
            return "https://bbs-api.miyoushe.com"
        case (.bbs, .os):
            return "https://bbs-api-os.hoyolab.com"
        case (.takumi, .cn):
            return "https://api-takumi.mihoyo.com"
        case (.takumi, .os):
            return "https://sg-public-api.hoyolab.com"
        case (.takumiRecord, .cn):
            return "https://api-takumi-record.mihoyo.com"
        case (.takumiRecord, .os):
            return "https://bbs-api-os.hoyolab.com"
        case (.hk4eAPI, .cn):
            return "https://hk4e-api.mihoyo.com"
        case (.hk4eAPI, .os):
            return "https://sg-hk4e-api.hoyoverse.com"
        case (.checkin, .cn):
            return "https://api-takumi.mihoyo.com"
        case (.checkin, .os):
            return "https://sg-act-public-api.hoyolab.com"
        case (.accountOS, _):
            return "https://api-account-os.hoyolab.com"
        case (.osTakumiLegacy, _):
            return "https://api-os-takumi.mihoyo.com"
        case (.operation(let game), .cn):
            let segment = game == .zzz ? "nap" : game.rawValue
            return "https://public-operation-\(segment).mihoyo.com"
        case (.operation(let game), .os):
            let segment = game == .zzz ? "nap" : game.rawValue
            return "https://public-operation-\(segment)-sg.hoyoverse.com"
        }
    }
}

public enum AuthMode: Sendable, Hashable {
    case anonymous
    case porteSToken
    case appSToken
    case webCookie
    case cookieTokenOnly
    case ltokenOnly
}

public enum SignMode: Sendable, Hashable {
    case unsigned
    case porteDS2
    case appDS1
    case appDS2
    case webDS2
}

public struct RequestOverrides: Sendable {
    public var authMode: AuthMode?
    public var signMode: SignMode?
    public var allowAutoRefresh: Bool?
    public var extraHeaders: [String: String]
    public var timeoutSeconds: TimeInterval?
    /// 触发战绩风控时提供给 `toolcomsrv/risk` 的游戏 ID（`2` 原神 / `6` 星铁 / `8` 绝区零）。
    public var challengeGameID: String?

    public init(
        authMode: AuthMode? = nil,
        signMode: SignMode? = nil,
        allowAutoRefresh: Bool? = nil,
        extraHeaders: [String: String] = [:],
        timeoutSeconds: TimeInterval? = nil,
        challengeGameID: String? = nil
    ) {
        self.authMode = authMode
        self.signMode = signMode
        self.allowAutoRefresh = allowAutoRefresh
        self.extraHeaders = extraHeaders
        self.timeoutSeconds = timeoutSeconds
        self.challengeGameID = challengeGameID
    }
}

/// 指示管线如何获取当前请求使用的会话：
/// 正常业务传 `.account(UUID)` 实时从内存缓存取最新换票结果；登录入库前验活传 `.ephemeral`。
public enum RequestAuthContext: Sendable {
    case none
    case account(UUID)
    case ephemeral(AccountSession)
}

/// 声明式端点规格。
public struct EndpointSpec<DTO: Decodable & Sendable>: Sendable {
    public let region: AccountRegion
    public let host: EndpointHost
    public let path: String
    public let method: HTTPMethod
    public let queryItems: [URLQueryItem]
    public let bodyData: Data?
    public let profile: RequestProfile
    public let overrides: RequestOverrides

    public init(
        region: AccountRegion,
        host: EndpointHost,
        path: String,
        method: HTTPMethod,
        queryItems: [URLQueryItem] = [],
        bodyData: Data? = nil,
        profile: RequestProfile,
        overrides: RequestOverrides = RequestOverrides()
    ) {
        self.region = region
        self.host = host
        self.path = path
        self.method = method
        self.queryItems = queryItems
        self.bodyData = bodyData
        self.profile = profile
        self.overrides = overrides
    }

    public static func encodeJSONBody<Body: Encodable>(_ body: Body) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(body)
    }

    public var resolvedAuthMode: AuthMode {
        if let override = overrides.authMode {
            return override
        }
        switch profile {
        case .deviceFP, .operation:
            return .anonymous
        case .porte:
            return .anonymous
        case .appNative:
            return .appSToken
        case .h5Record, .checkin:
            return .webCookie
        }
    }

    public var resolvedSignMode: SignMode {
        if let override = overrides.signMode {
            return override
        }
        switch profile {
        case .deviceFP, .operation:
            return .unsigned
        case .porte:
            return .porteDS2
        case .appNative:
            // OS 原生全线走 DS2，CN 原生普通接口默认 DS1（如 signIn 单独覆写为 .appDS2）。
            return region == .cn ? .appDS1 : .appDS2
        case .h5Record:
            return .webDS2
        case .checkin:
            // CN 签到虽暂未强校验 DS，按高危头一致性原则仍附带 4X DS2；OS 签到官方无 DS。
            return region == .cn ? .webDS2 : .unsigned
        }
    }

    public var shouldAutoRefresh: Bool {
        if let override = overrides.allowAutoRefresh {
            return override
        }
        switch resolvedAuthMode {
        case .webCookie, .cookieTokenOnly, .ltokenOnly:
            return true
        case .anonymous, .porteSToken, .appSToken:
            return false
        }
    }
}

/// 通用米哈游响应信封：`data` 必须声明为可选，先判 `retcode` 再解包，
/// 防止业务报错返回 `data: null` 或 `{}` 时被 JSON 解码失败吞掉真实错误码。
public struct APIEnvelope<DTO: Decodable & Sendable>: Decodable, Sendable {
    public let retcode: Int
    public let message: String
    public let data: DTO?
}

public struct EmptyDTO: Decodable, Sendable {
    public init() {}
}
