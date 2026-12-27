import Foundation
import MiraDomain

/// 按 `RequestProfile` 与区服上下文将服务端 `retcode` 映射为精确的语义 `MiraError`。
/// 关键隔离：`Operation` 域（抽卡日志）的 `-100`/`-101` 表示 `authkey` 失效，绝不可误判为通行证登录过期。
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
        if profile == .operation, retcode == -100 || retcode == -101 {
            return .gachaAuthKeyInvalid
        }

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
        case -3208:
            return .invalidCredentials
        case -3205:
            return .invalidVerificationCode
        case -3003:
            return .actionTicketExpired
        case -3501:
            return .qrExpired
        case -3505:
            return .qrCancelledOnDevice
        case -3506:
            return .qrRiskBlocked
        case -3235 where region == .cn, -3239 where region == .os, -3240 where region == .os:
            let header = responseHeaders["x-rpc-verify"] ?? ""
            return .riskVerificationRequired(
                VerificationPayload(region: region, retcode: retcode, rawVerifyHeader: header)
            )
        case -3201:
            return .accountRestricted(.banned, retcode: retcode)
        case -3254, -3105:
            return .accountRestricted(.protectiveBanResetPassword, retcode: retcode)
        case -4400:
            return .accountRestricted(.locked, retcode: retcode)
        case -3104:
            return .accountRestricted(.loginRejected, retcode: retcode)
        case -3264:
            return .accountRestricted(.vietnamRealnameRequired, retcode: retcode)
        case -4228 ... -4210 where region == .os:
            return .ageGateBlocked(retcode: retcode)
        case -5003 where profile == .checkin:
            return .alreadyCheckedIn
        case -10_002, 10_104:
            return .noGameRole
        case 10_041:
            return .deviceFPMissing
        default:
            return .serverError(retcode: retcode, message: serverMessage, endpoint: endpoint)
        }
    }
}
