import Foundation

public enum CaptchaVersion: Int, Sendable, Codable, Hashable {
    case v3 = 3
    case v4 = 4
}

/// 统一极验入参，屏蔽各网关信封差异。
public struct CaptchaChallenge: Sendable, Hashable {
    public let version: CaptchaVersion
    /// 决定 v4 是否注入 OS 专属私有节点 `captchami.com`。
    public let region: AccountRegion
    public let contextTitle: String
    public let gt: String?
    public let challenge: String?
    public let captchaID: String?
    public let riskType: String?
    /// Porte / SmartCaptcha 链路要求透传 `{"session_id":"..."}`，供服务端关联会话。
    public let userInfo: String?

    public init(
        version: CaptchaVersion,
        region: AccountRegion,
        contextTitle: String,
        gt: String? = nil,
        challenge: String? = nil,
        captchaID: String? = nil,
        riskType: String? = nil,
        userInfo: String? = nil
    ) {
        self.version = version
        self.region = region
        self.contextTitle = contextTitle
        self.gt = gt
        self.challenge = challenge
        self.captchaID = captchaID
        self.riskType = riskType
        self.userInfo = userInfo
    }
}

/// 极验回调产物，同时保留原始 JSON 字符串（供 Porte/SmartCaptcha 做 Base64 回传）与解包后的 v3/v4 字段。
public struct CaptchaSolution: Sendable, Hashable {
    public let rawResultJSON: String
    public let geetestChallenge: String?
    public let geetestValidate: String?
    public let geetestSeccode: String?
    public let lotNumber: String?
    public let passToken: String?
    public let genTime: String?
    public let captchaOutput: String?

    public init(
        rawResultJSON: String,
        geetestChallenge: String? = nil,
        geetestValidate: String? = nil,
        geetestSeccode: String? = nil,
        lotNumber: String? = nil,
        passToken: String? = nil,
        genTime: String? = nil,
        captchaOutput: String? = nil
    ) {
        self.rawResultJSON = rawResultJSON
        self.geetestChallenge = geetestChallenge
        self.geetestValidate = geetestValidate
        self.geetestSeccode = geetestSeccode
        self.lotNumber = lotNumber
        self.passToken = passToken
        self.genTime = genTime
        self.captchaOutput = captchaOutput
    }
}

/// 人机校验回调协议（解耦 `MiraNetwork` 与 UI/WebKit）。
public protocol CaptchaSolving: Sendable {
    @MainActor
    func solve(_ challenge: CaptchaChallenge) async throws -> CaptchaSolution
}
