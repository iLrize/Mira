import Foundation
import MiraDomain

public nonisolated enum ErrorRecoveryAction: Sendable, Equatable, Hashable {
    case retry
    case relogin(accountID: UUID?)
    case openOfficialSite(AccountRegion)
    case importGachaURL
}

public nonisolated struct ErrorPresentation: Sendable, Equatable, Hashable {
    public let title: String
    public let message: String
    public let recoveryAction: ErrorRecoveryAction?
    public let diagnosticCode: String

    public init(
        title: String,
        message: String,
        recoveryAction: ErrorRecoveryAction? = nil,
        diagnosticCode: String
    ) {
        self.title = title
        self.message = message
        self.recoveryAction = recoveryAction
        self.diagnosticCode = diagnosticCode
    }
}

/// 将 `MiraError` 映射为面向用户的本地化提示（主文案不暴露 `retcode` 等协议词）。
public nonisolated enum ErrorPresentationMapper {
    public static func map(_ error: any Error) -> ErrorPresentation {
        if let miraError = error as? MiraError {
            return map(miraError)
        }
        return ErrorPresentation(
            title: String(localized: .errorGenericTitle),
            message: String(localized: .errorGenericMessage),
            recoveryAction: .retry,
            diagnosticCode: "UNKNOWN"
        )
    }

    public static func map(_ error: MiraError) -> ErrorPresentation {
        let code = error.diagnosticCode
        switch error {
        case .networkUnavailable:
            return ErrorPresentation(
                title: String(localized: .errorNetworkTitle),
                message: String(localized: .errorNetworkMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .timeout:
            return ErrorPresentation(
                title: String(localized: .errorTimeoutTitle),
                message: String(localized: .errorTimeoutMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .httpStatus, .decodingFailed:
            return ErrorPresentation(
                title: String(localized: .errorResponseTitle),
                message: String(localized: .errorResponseMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .sessionExpired(let accountID):
            return ErrorPresentation(
                title: String(localized: .errorSessionTitle),
                message: String(localized: .errorSessionMessage),
                recoveryAction: .relogin(accountID: accountID),
                diagnosticCode: code
            )
        case .gachaAuthKeyInvalid:
            return ErrorPresentation(
                title: String(localized: .errorGachaAuthTitle),
                message: String(localized: .errorGachaAuthMessage),
                recoveryAction: .importGachaURL,
                diagnosticCode: code
            )
        case .invalidCredentials:
            return ErrorPresentation(
                title: String(localized: .errorCredentialsTitle),
                message: String(localized: .errorCredentialsMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .invalidVerificationCode:
            return ErrorPresentation(
                title: String(localized: .errorVerifyCodeTitle),
                message: String(localized: .errorVerifyCodeMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .actionTicketExpired:
            return ErrorPresentation(
                title: String(localized: .errorTicketTitle),
                message: String(localized: .errorTicketMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .invalidCredentialFormat:
            return ErrorPresentation(
                title: String(localized: .errorImportFormatTitle),
                message: String(localized: .errorImportFormatMessage),
                recoveryAction: nil,
                diagnosticCode: code
            )
        case .qrExpired:
            return ErrorPresentation(
                title: String(localized: .errorQrExpiredTitle),
                message: String(localized: .errorQrExpiredMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .qrCancelledOnDevice:
            return ErrorPresentation(
                title: String(localized: .errorQrCancelledTitle),
                message: String(localized: .errorQrCancelledMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .qrRiskBlocked:
            return ErrorPresentation(
                title: String(localized: .errorQrRiskTitle),
                message: String(localized: .errorQrRiskMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .rateLimited:
            return ErrorPresentation(
                title: String(localized: .errorRateLimitTitle),
                message: String(localized: .errorRateLimitMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .signatureInvalid:
            return ErrorPresentation(
                title: String(localized: .errorSignatureTitle),
                message: String(localized: .errorSignatureMessage),
                recoveryAction: nil,
                diagnosticCode: code
            )
        case .captchaCancelled, .captchaRequiredInBackground:
            return ErrorPresentation(
                title: String(localized: .errorCaptchaNeededTitle),
                message: String(localized: .errorCaptchaNeededMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .captchaFailed, .riskRetryExceeded:
            return ErrorPresentation(
                title: String(localized: .errorCaptchaFailedTitle),
                message: String(localized: .errorCaptchaFailedMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .verificationCancelled, .riskVerificationRequired:
            return ErrorPresentation(
                title: String(localized: .errorVerifyRequiredTitle),
                message: String(localized: .errorVerifyRequiredMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .accountRestricted(let reason, _):
            let message: String
            switch reason {
            case .protectiveBanResetPassword:
                message = String(localized: .errorRestrictedResetPassword)
            case .locked:
                message = String(localized: .errorRestrictedLocked)
            case .vietnamRealnameRequired:
                message = String(localized: .errorRestrictedVnRealname)
            case .banned, .loginRejected:
                message = String(localized: .errorRestrictedBanned)
            }
            return ErrorPresentation(
                title: String(localized: .errorRestrictedTitle),
                message: message,
                recoveryAction: .openOfficialSite(.cn),
                diagnosticCode: code
            )
        case .ageGateBlocked:
            return ErrorPresentation(
                title: String(localized: .errorAgeGateTitle),
                message: String(localized: .errorAgeGateMessage),
                recoveryAction: .openOfficialSite(.os),
                diagnosticCode: code
            )
        case .alreadyCheckedIn:
            return ErrorPresentation(
                title: String(localized: .errorAlreadySignedTitle),
                message: String(localized: .errorAlreadySignedMessage),
                recoveryAction: nil,
                diagnosticCode: code
            )
        case .noGameRole:
            return ErrorPresentation(
                title: String(localized: .errorNoRoleTitle),
                message: String(localized: .errorNoRoleMessage),
                recoveryAction: nil,
                diagnosticCode: code
            )
        case .deviceFPMissing:
            return ErrorPresentation(
                title: String(localized: .errorDeviceFpTitle),
                message: String(localized: .errorDeviceFpMessage),
                recoveryAction: .retry,
                diagnosticCode: code
            )
        case .storageUnavailable, .keychainFailure:
            return ErrorPresentation(
                title: String(localized: .errorStorageTitle),
                message: String(localized: .errorStorageMessage),
                recoveryAction: nil,
                diagnosticCode: code
            )
        case .invalidGachaURL:
            return ErrorPresentation(
                title: String(localized: .errorGachaUrlTitle),
                message: String(localized: .errorGachaUrlMessage),
                recoveryAction: nil,
                diagnosticCode: code
            )
        case .unsupportedArchiveFormat:
            return ErrorPresentation(
                title: String(localized: .errorUigfFormatTitle),
                message: String(localized: .errorUigfFormatMessage),
                recoveryAction: nil,
                diagnosticCode: code
            )
        case .serverError(_, let message, _):
            return ErrorPresentation(
                title: String(localized: .errorServerTitle),
                message: message.isEmpty
                    ? String(localized: .errorGenericMessage)
                    : message,
                recoveryAction: .retry,
                diagnosticCode: code
            )
        }
    }
}
