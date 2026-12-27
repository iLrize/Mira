import Foundation
import MiraDomain
import MiraNetwork

nonisolated enum CNDirectAuthEndpoints {
    // MARK: - 直连密码与短信登录

    static func loginByPassword(
        encryptedAccount: String,
        encryptedPassword: String
    ) throws -> EndpointSpec<PorteLoginEntityDTO> {
        let body = try EndpointSpec<PorteLoginEntityDTO>.encodeJSONBody([
            "account": encryptedAccount,
            "password": encryptedPassword,
        ])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-passport/app/loginByPassword",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func createLoginCaptcha(
        encryptedAreaCode: String,
        encryptedMobile: String
    ) throws -> EndpointSpec<CNSendCaptchaDTO> {
        let body = try EndpointSpec<CNSendCaptchaDTO>.encodeJSONBody([
            "area_code": encryptedAreaCode,
            "mobile": encryptedMobile,
        ])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-verifier/verifier/createLoginCaptcha",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func loginByMobileCaptcha(
        encryptedAreaCode: String,
        encryptedMobile: String,
        captcha: String,
        actionType: String
    ) throws -> EndpointSpec<PorteLoginEntityDTO> {
        let body = try EndpointSpec<PorteLoginEntityDTO>.encodeJSONBody([
            "area_code": encryptedAreaCode,
            "mobile": encryptedMobile,
            "captcha": captcha,
            "action_type": actionType,
        ])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-passport/app/loginByMobileCaptcha",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    // MARK: - CN `-3235` 风控报备、核销与 SmartCaptcha

    /// 须同时传外层 `action_ticket` 与内层 `risk_ticket`。
    static func markRiskAction(
        actionTicket: String,
        riskTicket: String
    ) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody([
            "action_ticket": actionTicket,
            "risk_ticket": riskTicket,
        ])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-passport/passport/markRiskAction",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func checkRiskVerified(actionTicket: String) throws -> EndpointSpec<PorteLoginEntityDTO> {
        let body = try EndpointSpec<PorteLoginEntityDTO>.encodeJSONBody(["action_ticket": actionTicket])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-passport/app/checkRiskVerified",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func createSmartCaptcha(ticket: String) throws -> EndpointSpec<SmartCaptchaCreateDTO> {
        let body = try EndpointSpec<SmartCaptchaCreateDTO>.encodeJSONBody(["ticket": ticket])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/common/aigis/api/createBySmartCaptchaTicket",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    /// 核销 SmartCaptcha：`check_data` 为纯 Base64，不可带 `session_id;` 前缀。
    static func checkSmartCaptcha(ticket: String, rawResultJSON: String) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody([
            "ticket": ticket,
            "check_data": Data(rawResultJSON.utf8).base64EncodedString(),
        ])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/common/aigis/api/checkSmartCaptcha",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    // MARK: - CN ActionTicket Verifier（`/account/ma-cn-verifier/verifier/*`）

    /// CN `getActionTicketInfo` 为 `GET` + Query（与 OS 的 `POST` 不同）。
    static func getActionTicketInfo(
        actionType: String,
        actionTicket: String
    ) -> EndpointSpec<ActionTicketInfoDTO> {
        EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-verifier/verifier/getActionTicketInfo",
            method: .get,
            queryItems: [
                URLQueryItem(name: "action_type", value: actionType),
                URLQueryItem(name: "action_ticket", value: actionTicket),
            ],
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func modifyActionTicketVerifyMethod(
        actionType: String,
        actionTicket: String,
        verifyMethods: [Int]
    ) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody(
            CNModifyVerifyMethodBody(
                actionTicket: actionTicket,
                actionType: actionType,
                verifyMethodCombination: CNModifyVerifyMethodBody.Combination(verifyMethods: verifyMethods)
            )
        )
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-verifier/verifier/modifyActionTicketVerifyMethod",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func createMobileCaptchaByActionTicket(
        actionType: String,
        actionTicket: String
    ) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody([
            "action_ticket": actionTicket,
            "action_type": actionType,
        ])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-verifier/verifier/createMobileCaptchaByActionTicket",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func createEmailCaptchaByActionTicket(
        actionType: String,
        actionTicket: String
    ) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody([
            "action_ticket": actionTicket,
            "action_type": actionType,
        ])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-verifier/verifier/createEmailCaptchaByActionTicket",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    /// CN 核验走分步 `verifyActionTicketPartly`，传单整型 `verify_method`。
    static func verifyActionTicketPartly(
        actionType: String,
        actionTicket: String,
        verifyMethod: Int,
        mobileCaptcha: String? = nil,
        emailCaptcha: String? = nil
    ) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody(
            CNVerifyPartlyBody(
                actionTicket: actionTicket,
                actionType: actionType,
                verifyMethod: verifyMethod,
                mobileCaptcha: mobileCaptcha,
                emailCaptcha: emailCaptcha
            )
        )
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-verifier/verifier/verifyActionTicketPartly",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }
}

nonisolated struct CNSendCaptchaDTO: Decodable, Sendable {
    let actionType: String
    let countdown: Int?

    enum CodingKeys: String, CodingKey {
        case actionType = "action_type"
        case countdown
    }
}

private nonisolated struct CNModifyVerifyMethodBody: Encodable {
    struct Combination: Encodable {
        let verifyMethods: [Int]

        enum CodingKeys: String, CodingKey {
            case verifyMethods = "verify_methods"
        }
    }

    let actionTicket: String
    let actionType: String
    let verifyMethodCombination: Combination

    enum CodingKeys: String, CodingKey {
        case actionTicket = "action_ticket"
        case actionType = "action_type"
        case verifyMethodCombination = "verify_method_combination"
    }
}

private nonisolated struct CNVerifyPartlyBody: Encodable {
    let actionTicket: String
    let actionType: String
    let verifyMethod: Int
    let mobileCaptcha: String?
    let emailCaptcha: String?

    enum CodingKeys: String, CodingKey {
        case actionTicket = "action_ticket"
        case actionType = "action_type"
        case verifyMethod = "verify_method"
        case mobileCaptcha = "mobile_captcha"
        case emailCaptcha = "email_captcha"
    }
}
