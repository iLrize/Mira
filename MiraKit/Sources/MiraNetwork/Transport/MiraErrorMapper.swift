import Foundation
import MiraDomain

/// 按 `RequestProfile` 与区服上下文将服务端 `retcode` 映射为精确的语义 `MiraError`。
public enum MiraErrorMapper {
    public static func map(
        profile: RequestProfile,
        region: AccountRegion,
        endpoint: String,
        retcode: Int,
        serverMessage: String,
        responseHeaders: [String: String],
        accountID: UUID?
    ) -> MiraError {
        switch retcode {
        case -100:
            return .sessionExpired(accountID: accountID)
        case -3260 where region == .cn:
            // CN SDK 校验封禁码同 -100 清除登录态。
            return .sessionExpired(accountID: accountID)
        case -110, -3006, -3206, -2016:
            return .rateLimited
        case -10_001:
            return .signatureInvalid
        case -3102:
            return .captchaFailed
        case -3501:
            return .qrExpired
        case -3505:
            return .qrCancelledOnDevice
        case -3506:
            return .qrRiskBlocked
        case -10_002, 10_104:
            return .noGameRole
        case 10_041:
            return .deviceFPMissing
        default:
            return .serverError(retcode: retcode, message: serverMessage, endpoint: endpoint)
        }
    }
}
