import Foundation
import MiraDomain

/// 通用 HTTP 网关极验处理器（Porte `-3101`）。
/// 保持无状态纯函数式入口，使 `CoreTransportExecutor` 聚焦核心传输管线。
enum GatewayCaptchaHandler {
    static func resolveIfApplicable<DTO>(
        endpoint: EndpointSpec<DTO>,
        retcode: Int,
        responseHeaders: [String: String],
        auth: RequestAuthContext,
        session: AccountSession?,
        solver: any CaptchaSolving,
        executor: CoreTransportExecutor
    ) async throws -> [String: String]? {
        // 网关 A1：Porte -3101（响应头 x-rpc-aigis 内嵌二次 JSON）。
        if endpoint.profile == .porte, retcode == -3101,
            let rawHeader = responseHeaders["x-rpc-aigis"],
            let aigis = parseAigisHeader(rawHeader)
        {
            let challenge = aigis.toCaptchaChallenge(
                region: endpoint.region,
                contextTitle: session?.effectiveDisplayName ?? endpoint.region.rawValue.uppercased()
            )
            let solution = try await solver.solve(challenge)
            let encoded = Data(solution.rawResultJSON.utf8).base64EncodedString()
            return ["x-rpc-aigis": "\(aigis.sessionID);\(encoded)"]
        }

        return nil
    }
}
