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

/// 从 `x-rpc-verify` 提取的风控二验载荷（CN `-3235` / OS `-3239,-3240`）。
public struct VerificationPayload: Sendable, Equatable, Hashable {
    public let region: AccountRegion
    public let retcode: Int
    public let rawVerifyHeader: String

    public init(region: AccountRegion, retcode: Int, rawVerifyHeader: String) {
        self.region = region
        self.retcode = retcode
        self.rawVerifyHeader = rawVerifyHeader
    }
}

public struct VerificationRequest: Sendable, Equatable, Hashable {
    public let region: AccountRegion
    /// 内层 Verifier 票据（来自 `verify_str.ticket` 或 `risk_actions[i].ticket`），而非 CN 外层登录会话 `action_ticket`。
    public let actionTicket: String
    public let actionType: String
    public let verifyStr: String
    /// 透传触发风控的原始登录临时会话，确保二验请求与登录请求使用同一套 `device_id`、`device_fp` 与 OS 区域节点。
    public let ephemeralSession: AccountSession?
    /// 遇实人认证、申诉问卷等非常规核验时，回落加载官方 `#/security-verification` 页面。
    public let fallbackURL: URL?

    public init(
        region: AccountRegion,
        actionTicket: String,
        actionType: String = "verify_for_component",
        verifyStr: String,
        ephemeralSession: AccountSession? = nil,
        fallbackURL: URL? = nil
    ) {
        self.region = region
        self.actionTicket = actionTicket
        self.actionType = actionType
        self.verifyStr = verifyStr
        self.ephemeralSession = ephemeralSession
        self.fallbackURL = fallbackURL
    }
}

public enum VerificationOutcome: Sendable, Equatable, Hashable {
    case verified
    case cancelled
}

/// 人机校验回调协议（解耦 `MiraNetwork` 与 UI/WebKit）。
public protocol CaptchaSolving: Sendable {
    @MainActor
    func solve(_ challenge: CaptchaChallenge) async throws -> CaptchaSolution
}

/// 身份二验协议：`Mira` 走官方 WebView，`MiraDirect` 走纯 HTTP 表单。
public protocol IdentityVerifying: Sendable {
    @MainActor
    func verify(_ request: VerificationRequest) async throws -> VerificationOutcome
}
