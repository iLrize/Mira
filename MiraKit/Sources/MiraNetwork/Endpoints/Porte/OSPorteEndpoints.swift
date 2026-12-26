import Foundation
import MiraDomain

enum OSPorteEndpoints {
    // MARK: - 会话验活与换票

    static func verifyCookieToken() -> EndpointSpec<PorteVerifyWrapperDTO> {
        EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-passport/token/verifyCookieToken",
            method: .post,
            bodyData: Data("{}".utf8),
            profile: .porte,
            overrides: RequestOverrides(authMode: .cookieTokenOnly, signMode: .unsigned, allowAutoRefresh: false)
        )
    }

    /// OS 服务端路径中 `T` 为大写（`verifyLToken`），与 CN 路径存在大小写差异。
    static func verifyLtoken() -> EndpointSpec<PorteVerifyWrapperDTO> {
        EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-passport/token/verifyLToken",
            method: .post,
            bodyData: Data("{}".utf8),
            profile: .porte,
            overrides: RequestOverrides(authMode: .ltokenOnly, signMode: .unsigned, allowAutoRefresh: false)
        )
    }

    static func verifySToken() -> EndpointSpec<PorteVerifyWrapperDTO> {
        EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-passport/token/verifySToken",
            method: .post,
            queryItems: [URLQueryItem(name: "lrsag", value: "1")],
            bodyData: Data("{}".utf8),
            profile: .porte,
            overrides: RequestOverrides(authMode: .porteSToken, signMode: .unsigned, allowAutoRefresh: false)
        )
    }

    /// OS 官方 `AgeGateInterceptor` 要求附带静态 `lrsag=1`。
    static func getBySToken(dstTokenTypes: [Int] = [2, 4]) throws -> EndpointSpec<OSGetBySTokenResponseDTO> {
        let body = try EndpointSpec<OSGetBySTokenResponseDTO>.encodeJSONBody(
            GetBySTokenBody(dstTokenTypes: dstTokenTypes)
        )
        return EndpointSpec(
            region: .os,
            host: .passport,
            path: "/account/ma-passport/token/getBySToken",
            method: .post,
            queryItems: [URLQueryItem(name: "lrsag", value: "1")],
            bodyData: body,
            profile: .porte,
            overrides: RequestOverrides(authMode: .porteSToken, allowAutoRefresh: false)
        )
    }
}

// MARK: - OS 会话换票请求体/响应 DTO

private struct GetBySTokenBody: Encodable {
    let dstTokenTypes: [Int]

    enum CodingKeys: String, CodingKey {
        case dstTokenTypes = "dst_token_types"
    }
}

struct OSGetBySTokenResponseDTO: Decodable, Sendable {
    struct TokenItem: Decodable, Sendable {
        let token: String
        let tokenType: Int

        enum CodingKeys: String, CodingKey {
            case token
            case tokenType = "token_type"
        }
    }

    let tokens: [TokenItem]
}
