import Foundation
import MiraDomain
import MiraNetwork

/// CN 短信验证码登录服务（两步闭环：缓存发码响应的 `action_type` 与设备态，在提交时原样回传）。
@MainActor
public final class SMSLoginService {
    private let directAuthAPI: PorteDirectAuthAPI
    private let deviceFPService: DeviceFPService
    private let riskCoordinator: DirectRiskCoordinator
    private var pendingSession: AccountSession?
    private var pendingActionType: String?

    public init(
        directAuthAPI: PorteDirectAuthAPI,
        deviceFPService: DeviceFPService,
        riskCoordinator: DirectRiskCoordinator
    ) {
        self.directAuthAPI = directAuthAPI
        self.deviceFPService = deviceFPService
        self.riskCoordinator = riskCoordinator
    }

    public func sendCaptcha(areaCode: String, mobile: String) async throws -> Int {
        let initialDevice = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)
        let readyDevice = try await deviceFPService.ensureFingerprint(for: initialDevice, region: .cn)
        let ephemeral = AccountSession(
            regionContext: .cn,
            aid: "",
            mid: "",
            displayName: mobile,
            credentialTier: .fullSToken,
            deviceState: readyDevice
        )
        let result = try await directAuthAPI.createCNLoginCaptcha(
            areaCode: areaCode,
            mobile: mobile,
            ephemeralSession: ephemeral
        )
        pendingSession = ephemeral
        pendingActionType = result.actionType
        return result.countdown
    }

    public func submitLogin(areaCode: String, mobile: String, code: String) async throws -> AuthenticatedCredentials {
        guard let ephemeral = pendingSession, let actionType = pendingActionType else {
            throw MiraError.actionTicketExpired
        }
        let output: PorteLoginOutput
        do {
            output = try await directAuthAPI.loginCNByMobileCaptcha(
                areaCode: areaCode,
                mobile: mobile,
                captcha: code,
                actionType: actionType,
                ephemeralSession: ephemeral
            )
        } catch MiraError.riskVerificationRequired(let payload) {
            output = try await riskCoordinator.resolveLoginRisk(
                payload: payload,
                ephemeralSession: ephemeral
            ) { _ in
                throw MiraError.verificationCancelled
            }
        }
        return AuthenticatedCredentials(
            regionContext: .cn,
            aid: output.userInfo.aid,
            mid: output.userInfo.mid,
            displayName: output.userInfo.displayName,
            credentialTier: .fullSToken,
            stoken: output.stoken,
            usedDeviceState: ephemeral.deviceState
        )
    }
}
