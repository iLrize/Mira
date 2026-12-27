import Foundation

public enum AccountRestrictionReason: String, Sendable, Codable, Equatable, Hashable {
    case banned
    case protectiveBanResetPassword
    case locked
    case loginRejected
    case vietnamRealnameRequired
}

/// 语义错误模型：不承载本地化文案（由 `ErrorPresentationMapper` 映射）；`CancellationError` 须原生透传。
public enum MiraError: Error, Sendable, Equatable, Hashable, CustomDebugStringConvertible {
    case networkUnavailable
    case timeout
    case httpStatus(Int, endpoint: String)
    case decodingFailed(endpoint: String, detail: String)

    /// 账号会话失效（`-100` 换票失败或无 `stoken`、CN `-3260`）。
    case sessionExpired(accountID: UUID?)
    case invalidCredentials
    case invalidVerificationCode
    case actionTicketExpired
    case invalidCredentialFormat

    case qrExpired
    case qrCancelledOnDevice
    case qrRiskBlocked

    case rateLimited
    case signatureInvalid

    case captchaCancelled
    case captchaRequiredInBackground
    case captchaFailed
    case verificationCancelled
    case riskVerificationRequired(VerificationPayload)
    case riskRetryExceeded

    case accountRestricted(AccountRestrictionReason, retcode: Int)
    case ageGateBlocked(retcode: Int)

    case alreadyCheckedIn
    case noGameRole
    case deviceFPMissing

    case storageUnavailable(detail: String)
    case keychainFailure(status: Int32)

    case serverError(retcode: Int, message: String, endpoint: String)

    /// 稳定诊断编码，仅用于日志与技术诊断详情。
    public var diagnosticCode: String {
        switch self {
        case .networkUnavailable: "NET_UNAVAILABLE"
        case .timeout: "NET_TIMEOUT"
        case .httpStatus(let code, _): "NET_HTTP_\(code)"
        case .decodingFailed: "NET_DECODE_FAILED"
        case .sessionExpired: "AUTH_SESSION_EXPIRED"
        case .invalidCredentials: "AUTH_INVALID_CREDENTIALS"
        case .invalidVerificationCode: "AUTH_INVALID_CODE"
        case .actionTicketExpired: "AUTH_TICKET_EXPIRED"
        case .invalidCredentialFormat: "AUTH_INVALID_FORMAT"
        case .qrExpired: "AUTH_QR_EXPIRED"
        case .qrCancelledOnDevice: "AUTH_QR_CANCELLED"
        case .qrRiskBlocked: "AUTH_QR_RISK_BLOCKED"
        case .rateLimited: "API_RATE_LIMITED"
        case .signatureInvalid: "API_DS_INVALID"
        case .captchaCancelled: "RISK_CAPTCHA_CANCELLED"
        case .captchaRequiredInBackground: "RISK_CAPTCHA_BACKGROUND"
        case .captchaFailed: "RISK_CAPTCHA_FAILED"
        case .verificationCancelled: "RISK_VERIFY_CANCELLED"
        case .riskVerificationRequired(let payload): "RISK_VERIFY_\(payload.retcode)"
        case .riskRetryExceeded: "RISK_RETRY_EXCEEDED"
        case .accountRestricted(_, let retcode): "AUTH_RESTRICTED_\(retcode)"
        case .ageGateBlocked(let retcode): "AUTH_AGE_GATE_\(retcode)"
        case .alreadyCheckedIn: "CHECKIN_ALREADY_SIGNED"
        case .noGameRole: "BIZ_NO_GAME_ROLE"
        case .deviceFPMissing: "DEVICE_FP_MISSING"
        case .storageUnavailable: "STORAGE_UNAVAILABLE"
        case .keychainFailure(let status): "KEYCHAIN_\(status)"
        case .serverError(let retcode, _, _): "API_SERVER_\(retcode)"
        }
    }

    /// 供日志与调试器输出的结构化诊断描述（仅附带关键关联参数，避免与 `diagnosticCode` 重复）。
    public var debugDescription: String {
        switch self {
        case .httpStatus(let code, let endpoint):
            "\(diagnosticCode) status=\(code) endpoint=\(endpoint)"
        case .decodingFailed(let endpoint, let detail):
            "\(diagnosticCode) endpoint=\(endpoint) detail=\(detail)"
        case .sessionExpired(let accountID):
            "\(diagnosticCode) account=\(accountID.map(MiraLog.shortID) ?? "none")"
        case .riskVerificationRequired(let payload):
            "\(diagnosticCode) region=\(payload.region.rawValue) retcode=\(payload.retcode)"
        case .accountRestricted(let reason, let retcode):
            "\(diagnosticCode) reason=\(reason.rawValue) retcode=\(retcode)"
        case .storageUnavailable(let detail):
            "\(diagnosticCode) detail=\(detail)"
        case .serverError(let retcode, let message, let endpoint):
            "\(diagnosticCode) retcode=\(retcode) endpoint=\(endpoint) message=\(message)"
        default:
            diagnosticCode
        }
    }
}
