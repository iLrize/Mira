import Foundation
import MiraDomain
import MiraNetwork

nonisolated enum OSDirectAuthEndpoints {
    // MARK: - 直连密码登录与 SmartCaptcha

    static func appLoginByPassword(
        encryptedAccount: String,
        encryptedPassword: String
    ) throws -> EndpointSpec<PorteLoginEntityDTO> {
        let body = try EndpointSpec<PorteLoginEntityDTO>.encodeJSONBody([
            "account": encryptedAccount,
            "password": encryptedPassword,
        ])
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-passport/api/appLoginByPassword",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func createSmartCaptcha(ticket: String) throws -> EndpointSpec<SmartCaptchaCreateDTO> {
        let body = try EndpointSpec<SmartCaptchaCreateDTO>.encodeJSONBody(["ticket": ticket])
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/common/aigis/api/createBySmartCaptchaTicket",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func checkSmartCaptcha(ticket: String, rawResultJSON: String) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody([
            "ticket": ticket,
            "check_data": Data(rawResultJSON.utf8).base64EncodedString(),
        ])
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/common/aigis/api/checkSmartCaptcha",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    // MARK: - OS ActionTicket Verifier（`/account/ma-verifier/api/*`）

    /// OS `getActionTicketInfo` 为 `POST` + JSON body。
    static func getActionTicketInfo(
        actionType: String,
        actionTicket: String
    ) throws -> EndpointSpec<ActionTicketInfoDTO> {
        let body = try EndpointSpec<ActionTicketInfoDTO>.encodeJSONBody([
            "action_type": actionType,
            "action_ticket": actionTicket,
        ])
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-verifier/api/getActionTicketInfo",
            method: .post,
            bodyData: body,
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
            OSModifyVerifyMethodBody(
                actionType: actionType,
                actionTicket: actionTicket,
                verifyMethodCombination: OSVerifyMethodCombination(verifyMethods: verifyMethods)
            )
        )
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-verifier/api/modifyActionTicketVerifyMethod",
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
            "action_type": actionType,
            "action_ticket": actionTicket,
        ])
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-verifier/api/createEmailCaptchaByActionTicket",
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
            "action_type": actionType,
            "action_ticket": actionTicket,
        ])
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-verifier/api/createMobileCaptchaByActionTicket",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    /// OS 风控组件二验须调用 `verifyActionTicketPartly` 并传单整型 `verify_method`；调 `verifyActionTicket` 会报 `internal error`。
    static func verifyActionTicketPartly(
        actionType: String,
        actionTicket: String,
        verifyMethod: Int,
        mobileCaptcha: String? = nil,
        emailCaptcha: String? = nil
    ) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody(
            OSVerifyActionTicketPartlyBody(
                actionType: actionType,
                actionTicket: actionTicket,
                verifyMethod: verifyMethod,
                mobileCaptcha: mobileCaptcha,
                emailCaptcha: emailCaptcha
            )
        )
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-verifier/api/verifyActionTicketPartly",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func verifyActionTicket(
        actionType: String,
        actionTicket: String,
        verifyMethodCombination: [Int],
        mobileCaptcha: String? = nil,
        emailCaptcha: String? = nil
    ) throws -> EndpointSpec<EmptyDTO> {
        let body = try EndpointSpec<EmptyDTO>.encodeJSONBody(
            OSVerifyActionTicketBody(
                actionType: actionType,
                actionTicket: actionTicket,
                mobileCaptcha: mobileCaptcha,
                emailCaptcha: emailCaptcha,
                verifyMethodCombination: OSVerifyMethodCombination(verifyMethods: verifyMethodCombination)
            )
        )
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-verifier/api/verifyActionTicket",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }
}

/// OS `verify_method_combination` 须编码为 `{"verify_methods": [...]}` 嵌套对象，传裸数组会报 `-502`。
private nonisolated struct OSVerifyMethodCombination: Encodable {
    let verifyMethods: [Int]

    enum CodingKeys: String, CodingKey {
        case verifyMethods = "verify_methods"
    }
}

private nonisolated struct OSModifyVerifyMethodBody: Encodable {
    let actionType: String
    let actionTicket: String
    let verifyMethodCombination: OSVerifyMethodCombination

    enum CodingKeys: String, CodingKey {
        case actionType = "action_type"
        case actionTicket = "action_ticket"
        case verifyMethodCombination = "verify_method_combination"
    }
}

private nonisolated struct OSVerifyActionTicketPartlyBody: Encodable {
    let actionType: String
    let actionTicket: String
    let verifyMethod: Int
    let mobileCaptcha: String?
    let emailCaptcha: String?

    enum CodingKeys: String, CodingKey {
        case actionType = "action_type"
        case actionTicket = "action_ticket"
        case verifyMethod = "verify_method"
        case mobileCaptcha = "mobile_captcha"
        case emailCaptcha = "email_captcha"
    }
}

private nonisolated struct OSVerifyActionTicketBody: Encodable {
    let actionType: String
    let actionTicket: String
    let mobileCaptcha: String?
    let emailCaptcha: String?
    let verifyMethodCombination: OSVerifyMethodCombination

    enum CodingKeys: String, CodingKey {
        case actionType = "action_type"
        case actionTicket = "action_ticket"
        case mobileCaptcha = "mobile_captcha"
        case emailCaptcha = "email_captcha"
        case verifyMethodCombination = "verify_method_combination"
    }
}
