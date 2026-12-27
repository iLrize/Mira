import Foundation
import MiraDomain
import MiraNetwork
import MiraUI
import SwiftUI

/// 纯 HTTP `ActionTicket` 验证码二验协调器：支持单因子短信/邮箱时叠加原生表单，非常规核验回落至 `WebViewFallbackVerifier`。
@MainActor
@Observable
public final class HTTPActionTicketVerifier: IdentityVerifying {
    public struct ActiveForm: Identifiable {
        public let id = UUID()
        public let request: VerificationRequest
        public let info: ActionTicketVerificationInfo
        public let supportedMethods: [Int]
        public let ephemeralSession: AccountSession
    }

    /// macOS 根视图 `.sheet` 绑定；iOS 走 `TopMostModalPresenter`。
    public var activeForm: ActiveForm?
    private let directAuthAPI: PorteDirectAuthAPI
    private let webFallback: WebViewFallbackVerifier
    private var continuation: CheckedContinuation<VerificationOutcome, any Error>?
    #if os(iOS)
        private let modalPresenter = TopMostModalPresenter()
    #endif

    public init(directAuthAPI: PorteDirectAuthAPI, webFallback: WebViewFallbackVerifier) {
        self.directAuthAPI = directAuthAPI
        self.webFallback = webFallback
    }

    public func verify(_ request: VerificationRequest) async throws -> VerificationOutcome {
        // CN 强制绑手机等显式指定 fallbackURL 的场景直接交由官方网页处理。
        if request.fallbackURL != nil {
            return try await webFallback.verify(request)
        }

        let ephemeral =
            request.ephemeralSession
            ?? AccountSession(
                regionContext: request.region == .cn ? .cn : .os(passportRegion: .sg),
                aid: "",
                mid: "",
                displayName: "",
                credentialTier: .fullSToken,
                deviceState: DeviceTemplatePresets.makeInitialDeviceState(from: DeviceTemplatePresets.defaultIOS)
            )

        do {
            let info = try await directAuthAPI.getActionTicketInfo(
                region: request.region,
                actionType: request.actionType,
                actionTicket: request.actionTicket,
                ephemeralSession: ephemeral
            )
            if info.isAlreadyVerified {
                return .verified
            }

            let nativeMethods = info.supportedNativeSingleMethods
            guard !nativeMethods.isEmpty else {
                MiraLog.auth.info("Unsupported native verification methods, falling back to official WebView")
                return try await webFallback.verify(request)
            }

            let form = ActiveForm(
                request: request,
                info: info,
                supportedMethods: nativeMethods,
                ephemeralSession: ephemeral
            )
            if let existing = continuation {
                existing.resume(returning: .cancelled)
                continuation = nil
            }
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { cont in
                    self.continuation = cont
                    #if os(iOS)
                        modalPresenter.present(
                            detents: .medium,
                            content: {
                                VerificationCodeSheet(form: form, verifier: self) { [weak self] outcome in
                                    self?.finish(outcome: outcome)
                                }
                            },
                            onInteractiveDismiss: { [weak self] in
                                self?.finishWithoutDismiss(outcome: .cancelled)
                            }
                        )
                    #else
                        self.activeForm = form
                    #endif
                }
            } onCancel: {
                Task { @MainActor [weak self] in
                    self?.finish(outcome: .cancelled)
                }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            MiraLog.auth.notice(
                "ActionTicket info probe failed (\(error.localizedDescription, privacy: .public)), falling back to official WebView"
            )
            return try await webFallback.verify(request)
        }
    }

    /// 发送二验验证码；需先选定组合时自动调用 `modifyActionTicketVerifyMethod`。
    public func sendVerificationCode(
        form: ActiveForm,
        methodID: Int,
        modifyMethodFirst: Bool
    ) async throws {
        let ticket = form.info.resolvedActionTicket ?? form.request.actionTicket
        if modifyMethodFirst {
            try await directAuthAPI.modifyActionTicketVerifyMethod(
                region: form.request.region,
                actionType: form.request.actionType,
                actionTicket: ticket,
                verifyMethods: [methodID],
                ephemeralSession: form.ephemeralSession
            )
        }
        try await directAuthAPI.sendActionTicketCaptcha(
            region: form.request.region,
            actionType: form.request.actionType,
            actionTicket: ticket,
            methodID: methodID,
            ephemeralSession: form.ephemeralSession
        )
    }

    public func verifySubmittedCode(
        form: ActiveForm,
        methodID: Int,
        code: String,
        modifyMethodFirst: Bool
    ) async throws {
        let ticket = form.info.resolvedActionTicket ?? form.request.actionTicket
        if modifyMethodFirst {
            try await directAuthAPI.modifyActionTicketVerifyMethod(
                region: form.request.region,
                actionType: form.request.actionType,
                actionTicket: ticket,
                verifyMethods: [methodID],
                ephemeralSession: form.ephemeralSession
            )
        }
        try await directAuthAPI.verifyActionTicket(
            region: form.request.region,
            actionType: form.request.actionType,
            actionTicket: ticket,
            code: code,
            methodID: methodID,
            ephemeralSession: form.ephemeralSession
        )
    }

    public func finish(outcome: VerificationOutcome) {
        let cont = continuation
        continuation = nil
        activeForm = nil
        #if os(iOS)
            modalPresenter.dismiss {
                cont?.resume(returning: outcome)
            }
        #else
            cont?.resume(returning: outcome)
        #endif
    }

    private func finishWithoutDismiss(outcome: VerificationOutcome) {
        let cont = continuation
        continuation = nil
        activeForm = nil
        cont?.resume(returning: outcome)
    }
}
