import Foundation
import MiraDomain
import MiraNetwork

/// 直连密码登录服务（CN 1024-bit RSA / OS 2048-bit RSA + 自动衔接 `DirectRiskCoordinator`）。
@MainActor
public final class PasswordLoginService {
    private let directAuthAPI: PorteDirectAuthAPI
    private let deviceFPService: DeviceFPService
    private let riskCoordinator: DirectRiskCoordinator

    public init(
        directAuthAPI: PorteDirectAuthAPI,
        deviceFPService: DeviceFPService,
        riskCoordinator: DirectRiskCoordinator
    ) {
        self.directAuthAPI = directAuthAPI
        self.deviceFPService = deviceFPService
        self.riskCoordinator = riskCoordinator
    }

    public func login(
        region: AccountRegion,
        account: String,
        password: String
    ) async throws -> AuthenticatedCredentials {
        let initialDevice = DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)
        let readyDevice = try await deviceFPService.ensureFingerprint(for: initialDevice, region: region)
        let regionContext: RegionContext = region == .cn ? .cn : .os(passportRegion: .sg)
        let ephemeral = AccountSession(
            regionContext: regionContext,
            aid: "",
            mid: "",
            displayName: account,
            credentialTier: .fullSToken,
            deviceState: readyDevice
        )

        let output: PorteLoginOutput
        do {
            output = try await directAuthAPI.loginByPassword(
                region: region,
                account: account,
                password: password,
                ephemeralSession: ephemeral
            )
        } catch MiraError.riskVerificationRequired(let payload) {
            output = try await riskCoordinator.resolveLoginRisk(
                payload: payload,
                ephemeralSession: ephemeral
            ) { [directAuthAPI] verifyHeader in
                try await directAuthAPI.loginByPassword(
                    region: region,
                    account: account,
                    password: password,
                    ephemeralSession: ephemeral,
                    verifyHeader: verifyHeader
                )
            }
        }

        let finalRegionContext: RegionContext =
            region == .cn
            ? .cn
            : .os(passportRegion: directAuthAPI.resolvedOSPassportRegion(for: ephemeral))

        return AuthenticatedCredentials(
            regionContext: finalRegionContext,
            aid: output.userInfo.aid,
            mid: output.userInfo.mid,
            displayName: output.userInfo.displayName,
            credentialTier: .fullSToken,
            stoken: output.stoken,
            usedDeviceState: readyDevice
        )
    }
}
