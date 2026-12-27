import Foundation
import MiraDomain
import MiraNetwork

public nonisolated struct PorteLoginOutput: Sendable, Hashable {
    public let stoken: String
    public let userInfo: PorteUserInfo
    public let reactivateTicket: String?

    public init(stoken: String, userInfo: PorteUserInfo, reactivateTicket: String? = nil) {
        self.stoken = stoken
        self.userInfo = userInfo
        self.reactivateTicket = reactivateTicket
    }
}

public nonisolated struct SendMobileCaptchaOutput: Sendable, Hashable {
    /// 须在 `loginByMobileCaptcha` 原样回传（`login_by_captcha` 或 `regist`）。
    public let actionType: String
    public let countdown: Int

    public init(actionType: String, countdown: Int) {
        self.actionType = actionType
        self.countdown = countdown
    }
}

public nonisolated struct ActionTicketVerificationInfo: Sendable, Hashable {
    public let status: String
    public let resolvedActionTicket: String?
    public let captchaSent: Bool
    public let maskedMobile: String?
    public let maskedEmail: String?
    /// 服务端允许的验证方式组合列表（如 `[[1], [2]]` 表示支持单选短信或单选邮箱）。
    public let verifyMethodCombinations: [[Int]]
    public let chosenMethods: [Int]
    public let partlyVerifiedMethods: [Int]

    public init(
        status: String = "",
        resolvedActionTicket: String? = nil,
        captchaSent: Bool = false,
        maskedMobile: String? = nil,
        maskedEmail: String? = nil,
        verifyMethodCombinations: [[Int]] = [],
        chosenMethods: [Int] = [],
        partlyVerifiedMethods: [Int] = []
    ) {
        self.status = status
        self.resolvedActionTicket = resolvedActionTicket
        self.captchaSent = captchaSent
        self.maskedMobile = maskedMobile
        self.maskedEmail = maskedEmail
        self.verifyMethodCombinations = verifyMethodCombinations
        self.chosenMethods = chosenMethods
        self.partlyVerifiedMethods = partlyVerifiedMethods
    }

    public var isAlreadyVerified: Bool {
        status == "StatusVerified"
    }

    /// 筛选原生表单可完成的单因子方式（`1` 短信、`2` 邮箱）。
    public var supportedNativeSingleMethods: [Int] {
        var result: [Int] = []
        for combo in verifyMethodCombinations where combo.count == 1 {
            if let method = combo.first, method == 1 || method == 2, !result.contains(method) {
                result.append(method)
            }
        }
        return result
    }

    public var needsMethodSelection: Bool {
        chosenMethods.isEmpty && verifyMethodCombinations.count > 1
    }
}

nonisolated struct PorteLoginEntityDTO: Decodable, Sendable {
    struct TokenItem: Decodable, Sendable {
        let tokenType: Int
        let token: String

        enum CodingKeys: String, CodingKey {
            case tokenType = "token_type"
            case token
        }
    }

    struct ReactivateInfo: Decodable, Sendable {
        let required: Bool?
        let ticket: String?
    }

    let token: TokenItem?
    let userInfo: PorteUserInfoDTO?
    let reactivateInfo: ReactivateInfo?
    let reactivateActionTicket: String?

    enum CodingKeys: String, CodingKey {
        case token
        case userInfo = "user_info"
        case reactivateInfo = "reactivate_info"
        case reactivateActionTicket = "reactivate_action_ticket"
    }

    func toDomain(endpoint: String) throws -> PorteLoginOutput {
        guard let tokenValue = token?.token, let userInfo = userInfo?.toDomain() else {
            throw MiraError.decodingFailed(endpoint: endpoint, detail: "Missing token or user_info")
        }
        let reactivate =
            (reactivateInfo?.required == true ? reactivateInfo?.ticket : nil)
            ?? (reactivateActionTicket?.isEmpty == false ? reactivateActionTicket : nil)
        return PorteLoginOutput(stoken: tokenValue, userInfo: userInfo, reactivateTicket: reactivate)
    }
}

nonisolated struct SmartCaptchaCreateDTO: Decodable, Sendable {
    let sessionID: String
    let data: String

    enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
        case data
    }
}

nonisolated struct ActionTicketInfoDTO: Decodable, Sendable {
    struct Combination: Decodable, Sendable {
        let verifyMethods: [Int]

        enum CodingKeys: String, CodingKey {
            case verifyMethods = "verify_methods"
        }
    }

    struct VerifyInfo: Decodable, Sendable {
        let status: String?
        let verifyMethodCombinations: [Combination]?
        let chosenMethods: [Int]?
        let partlyVerifiedMethods: [Int]?

        enum CodingKeys: String, CodingKey {
            case status
            case verifyMethodCombinations = "verify_method_combinations"
            case chosenMethods = "chosen_methods"
            case partlyVerifiedMethods = "partly_verified_methods"
        }
    }

    let actionTicket: String?
    let captchaSent: Bool?
    let verifyInfo: VerifyInfo?
    let verifyMethodCombinations: [Combination]?
    let userInfo: PorteUserInfoDTO?

    enum CodingKeys: String, CodingKey {
        case actionTicket = "action_ticket"
        case captchaSent = "captcha_sent"
        case verifyInfo = "verify_info"
        case verifyMethodCombinations = "verify_method_combinations"
        case userInfo = "user_info"
    }

    func toDomain() -> ActionTicketVerificationInfo {
        let combinations = (verifyInfo?.verifyMethodCombinations ?? verifyMethodCombinations ?? []).map(\.verifyMethods)
        let normalizedTicket = actionTicket?.trimmingCharacters(in: .whitespacesAndNewlines)
        return ActionTicketVerificationInfo(
            status: verifyInfo?.status ?? "",
            resolvedActionTicket: normalizedTicket?.isEmpty == false ? normalizedTicket : nil,
            captchaSent: captchaSent ?? false,
            maskedMobile: userInfo?.mobile,
            maskedEmail: userInfo?.email,
            verifyMethodCombinations: combinations,
            chosenMethods: verifyInfo?.chosenMethods ?? [],
            partlyVerifiedMethods: verifyInfo?.partlyVerifiedMethods ?? []
        )
    }
}
