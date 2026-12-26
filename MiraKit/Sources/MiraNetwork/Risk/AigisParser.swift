import Foundation
import MiraDomain

/// 解析自 Porte 响应头 `x-rpc-aigis` 或 SmartCaptcha 响应的极验载荷。
public struct ParsedAigisPayload: Sendable, Equatable, Hashable {
    public let sessionID: String
    public let useV4: Bool
    public let gt: String?
    public let challenge: String?
    public let riskType: String?

    public init(
        sessionID: String,
        useV4: Bool,
        gt: String?,
        challenge: String?,
        riskType: String?
    ) {
        self.sessionID = sessionID
        self.useV4 = useV4
        self.gt = gt
        self.challenge = challenge
        self.riskType = riskType
    }

    public func toCaptchaChallenge(region: AccountRegion, contextTitle: String) -> CaptchaChallenge {
        let userInfo = "{\"session_id\":\"\(sessionID)\"}"
        if useV4 {
            return CaptchaChallenge(
                version: .v4,
                region: region,
                contextTitle: contextTitle,
                captchaID: gt,
                riskType: riskType,
                userInfo: userInfo
            )
        }
        return CaptchaChallenge(
            version: .v3,
            region: region,
            contextTitle: contextTitle,
            gt: gt,
            challenge: challenge,
            userInfo: userInfo
        )
    }
}

/// 解析双层 JSON 嵌套的 `x-rpc-aigis` 响应头，同时供通用传输层与 SmartCaptcha 复用。
public func parseAigisHeader(_ rawHeader: String) -> ParsedAigisPayload? {
    guard let outerData = rawHeader.data(using: .utf8),
        let outer = try? JSONDecoder().decode(AigisOuterDTO.self, from: outerData),
        let innerData = outer.data.data(using: .utf8),
        let inner = try? JSONDecoder().decode(AigisInnerDTO.self, from: innerData)
    else {
        return nil
    }
    return ParsedAigisPayload(
        sessionID: outer.sessionID,
        useV4: inner.useV4 ?? false,
        gt: inner.gt,
        challenge: inner.challenge,
        riskType: inner.riskType
    )
}

private struct AigisOuterDTO: Decodable {
    let sessionID: String
    let data: String

    enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
        case data
    }
}

private struct AigisInnerDTO: Decodable {
    let gt: String?
    let challenge: String?
    let useV4: Bool?
    let riskType: String?

    enum CodingKeys: String, CodingKey {
        case gt
        case challenge
        case useV4 = "use_v4"
        case riskType = "risk_type"
    }
}
