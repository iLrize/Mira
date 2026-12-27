import MiraDomain
import MiraNetwork
import MiraUI
import SwiftUI

/// `MiraDirect` 专属插件入口：注册直连账密/短信登录流与纯 HTTP 二验；App Store 目标不链接本模块。
@MainActor
public final class DirectAuthPlugin {
    public let directAuthAPI: PorteDirectAuthAPI
    public let httpVerifier: HTTPActionTicketVerifier
    private let passwordService: PasswordLoginService
    private let smsService: SMSLoginService

    public init(
        directAuthAPI: PorteDirectAuthAPI,
        deviceFPService: DeviceFPService,
        captchaSolver: any CaptchaSolving,
        webFallback: WebViewFallbackVerifier
    ) {
        self.directAuthAPI = directAuthAPI
        let verifier = HTTPActionTicketVerifier(directAuthAPI: directAuthAPI, webFallback: webFallback)
        self.httpVerifier = verifier
        let coordinator = DirectRiskCoordinator(
            directAuthAPI: directAuthAPI,
            captchaSolver: captchaSolver,
            verifier: verifier
        )
        self.passwordService = PasswordLoginService(
            directAuthAPI: directAuthAPI,
            deviceFPService: deviceFPService,
            riskCoordinator: coordinator
        )
        self.smsService = SMSLoginService(
            directAuthAPI: directAuthAPI,
            deviceFPService: deviceFPService,
            riskCoordinator: coordinator
        )
    }

    public var authFlows: [any AuthFlowPresenting] {
        [
            PasswordAuthFlowPresenter(service: passwordService),
            SMSAuthFlowPresenter(service: smsService),
        ]
    }
}

private struct PasswordAuthFlowPresenter: AuthFlowPresenting {
    let service: PasswordLoginService
    let descriptor = AuthMethodDescriptor(id: "direct.password", supportedRegions: [.cn, .os])
    let displayTitle = String(localized: .authOptionPasswordTitle)
    let subtitle = String(localized: .authOptionDirectSubtitle)
    let systemImage = "key.fill"

    func makeView(
        region: AccountRegion,
        onAuthenticated: @escaping @Sendable (AuthenticatedCredentials) async throws -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) -> AnyView {
        AnyView(
            PasswordLoginView(
                region: region,
                service: service,
                onAuthenticated: onAuthenticated,
                onCancel: onCancel
            )
        )
    }
}

private struct SMSAuthFlowPresenter: AuthFlowPresenting {
    let service: SMSLoginService
    let descriptor = AuthMethodDescriptor(id: "direct.sms", supportedRegions: [.cn])
    let displayTitle = String(localized: .authOptionSmsTitle)
    let subtitle = String(localized: .authOptionSmsSubtitle)
    let systemImage = "message.fill"

    func makeView(
        region: AccountRegion,
        onAuthenticated: @escaping @Sendable (AuthenticatedCredentials) async throws -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) -> AnyView {
        AnyView(
            SMSLoginView(
                service: service,
                onAuthenticated: onAuthenticated,
                onCancel: onCancel
            )
        )
    }
}
