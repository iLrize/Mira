import Foundation
import MiraDomain

enum CNPorteEndpoints {
    // MARK: - 会话验活与换票

    static func verifyCookieToken() -> EndpointSpec<PorteVerifyWrapperDTO> {
        EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-session/web/verifyCookieToken",
            method: .post,
            bodyData: Data("{}".utf8),
            profile: .porte,
            overrides: RequestOverrides(authMode: .cookieTokenOnly, allowAutoRefresh: false)
        )
    }

    static func verifyLtoken() -> EndpointSpec<PorteVerifyWrapperDTO> {
        EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-session/web/verifyLtoken",
            method: .post,
            bodyData: Data("{}".utf8),
            profile: .porte,
            overrides: RequestOverrides(authMode: .ltokenOnly, allowAutoRefresh: false)
        )
    }

    static func verifySToken(
        mid: String,
        token: String,
        refresh: Bool = false
    ) throws -> EndpointSpec<PorteVerifyWrapperDTO> {
        let body = try EndpointSpec<PorteVerifyWrapperDTO>.encodeJSONBody(
            VerifySTokenBody(mid: mid, token: token, refresh: refresh)
        )
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-session/app/verify",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    /// CN `stoken` 换票：`src_token` 必须是嵌套对象（传纯字符串会返回 `-502`）。
    static func exchangeToken(
        mid: String,
        stoken: String,
        dstTokenType: Int
    ) throws -> EndpointSpec<CNExchangeResponseDTO> {
        let body = try EndpointSpec<CNExchangeResponseDTO>.encodeJSONBody(
            ExchangeRequestBody(
                mid: mid,
                srcToken: ExchangeSourceToken(token: stoken, tokenType: 1),
                dstTokenType: dstTokenType
            )
        )
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-session/app/exchange",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    // MARK: - CN 扫码登录

    static func createQRLogin() -> EndpointSpec<CNCreateQRDTO> {
        EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-passport/app/createQRLogin",
            method: .post,
            bodyData: Data("{}".utf8),
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }

    static func queryQRLoginStatus(ticket: String) throws -> EndpointSpec<CNQueryQRDTO> {
        let body = try EndpointSpec<CNQueryQRDTO>.encodeJSONBody(["ticket": ticket])
        return EndpointSpec(
            region: .cn,
            host: .passport,
            path: "/account/ma-cn-passport/app/queryQRLoginStatus",
            method: .post,
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(allowAutoRefresh: false)
        )
    }
}

// MARK: - CN 会话与扫码请求体/响应 DTO

private struct VerifySTokenBody: Encodable {
    let mid: String
    let token: String
    let refresh: Bool
}

private struct ExchangeSourceToken: Encodable {
    let token: String
    let tokenType: Int

    enum CodingKeys: String, CodingKey {
        case token
        case tokenType = "token_type"
    }
}

private struct ExchangeRequestBody: Encodable {
    let mid: String
    let srcToken: ExchangeSourceToken
    let dstTokenType: Int

    enum CodingKeys: String, CodingKey {
        case mid
        case srcToken = "src_token"
        case dstTokenType = "dst_token_type"
    }
}

struct CNExchangeResponseDTO: Decodable, Sendable {
    struct TokenItem: Decodable, Sendable {
        let token: String
        let tokenType: Int

        enum CodingKeys: String, CodingKey {
            case token
            case tokenType = "token_type"
        }
    }

    let token: TokenItem
}

/// 线上 `createQRLogin` 真实响应体仅含 `url` 与 `ticket`（过期时间戳位于 `url` 的 `expire` Query 参数）。
struct CNCreateQRDTO: Decodable, Sendable {
    let url: String
    let ticket: String
}

struct CNQueryQRDTO: Decodable, Sendable {
    struct TokenItem: Decodable, Sendable {
        let tokenType: Int
        let token: String

        enum CodingKeys: String, CodingKey {
            case tokenType = "token_type"
            case token
        }
    }

    let status: String
    let tokens: [TokenItem]?
    let userInfo: PorteUserInfoDTO?

    enum CodingKeys: String, CodingKey {
        case status
        case tokens
        case userInfo = "user_info"
    }
}
