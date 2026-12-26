import Foundation
import MiraDomain

// MARK: - Porte 双区共享会话与扫码输出模型（抹平 CN aid Int 与 OS aid String 差异）

public struct PorteUserInfo: Sendable, Hashable {
    public let aid: String
    public let mid: String
    public let displayName: String

    public init(aid: String, mid: String, displayName: String) {
        self.aid = aid
        self.mid = mid
        self.displayName = displayName
    }
}

/// CN 扫码登录票据（线上 `createQRLogin` 仅返回 `url` 与 `ticket`，过期时间戳位于 `url` 的 `expire` 参数）。
public struct QRLoginTicket: Sendable, Hashable {
    public let url: String
    public let ticket: String
    public let expiresAt: Date

    public init(url: String, ticket: String, expiresAt: Date) {
        self.url = url
        self.ticket = ticket
        self.expiresAt = expiresAt
    }

    public func remainingSeconds(from now: Date = Date()) -> Int {
        max(Int(expiresAt.timeIntervalSince(now).rounded()), 0)
    }

    /// 优先从二维码 URL 的 `expire` Query 参数解析秒级时间戳，解析不到时按官方 120 秒有效期兜底。
    public static func resolveExpirationDate(from urlString: String, now: Date = Date()) -> Date {
        if let components = URLComponents(string: urlString),
            let expireRaw = components.queryItems?.first(where: { $0.name == "expire" })?.value,
            let timestamp = TimeInterval(expireRaw),
            timestamp > now.timeIntervalSince1970
        {
            return Date(timeIntervalSince1970: timestamp)
        }
        return now.addingTimeInterval(120)
    }
}

public enum QRLoginPollState: Sendable, Hashable {
    case created
    case scanned
    case confirmed(stoken: String, userInfo: PorteUserInfo)
}

// MARK: - Porte 双区共享解码 DTO

public struct FlexibleID: Decodable, Sendable {
    public let stringValue: String

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            stringValue = str
        } else if let intVal = try? container.decode(Int64.self) {
            stringValue = String(intVal)
        } else {
            stringValue = ""
        }
    }
}

public struct PorteUserInfoDTO: Decodable, Sendable {
    public let aid: FlexibleID
    public let mid: String
    public let accountName: String?
    public let mobile: String?
    public let email: String?

    enum CodingKeys: String, CodingKey {
        case aid
        case mid
        case accountName = "account_name"
        case mobile
        case email
    }

    public func toDomain() -> PorteUserInfo {
        let name = [mobile, email, accountName].compactMap { $0 }.first { !$0.isEmpty } ?? aid.stringValue
        return PorteUserInfo(aid: aid.stringValue, mid: mid, displayName: name)
    }
}

struct PorteVerifyWrapperDTO: Decodable, Sendable {
    let userInfo: PorteUserInfoDTO

    enum CodingKeys: String, CodingKey {
        case userInfo = "user_info"
    }
}
