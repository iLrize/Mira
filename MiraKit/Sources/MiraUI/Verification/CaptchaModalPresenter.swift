import Foundation
import MiraDomain
import SwiftUI
import WebKit

/// 人机校验弹窗协调器：iOS 经 `TopMostModalPresenter` 叠加弹出，避免与既有 `.sheet` 冲突。
@MainActor
@Observable
public final class CaptchaModalPresenter: CaptchaSolving {
    public struct ActiveSession: Identifiable {
        public let id = UUID()
        public let challenge: CaptchaChallenge
    }

    /// macOS 根视图 `.sheet` 绑定；iOS 走 `TopMostModalPresenter`。
    public var activeSession: ActiveSession?
    private var continuation: CheckedContinuation<CaptchaSolution, any Error>?
    #if os(iOS)
        private let modalPresenter = TopMostModalPresenter()
    #endif

    public init() {}

    public func solve(_ challenge: CaptchaChallenge) async throws -> CaptchaSolution {
        if let existing = continuation {
            existing.resume(throwing: MiraError.captchaCancelled)
            continuation = nil
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                self.continuation = cont
                #if os(iOS)
                    modalPresenter.present(
                        detents: .mediumAndLarge,
                        content: {
                            GeeTestSheetView(
                                challenge: challenge,
                                onSuccess: { [weak self] solution in
                                    self?.complete(with: solution)
                                },
                                onCancel: { [weak self] in
                                    self?.cancel()
                                }
                            )
                        },
                        onInteractiveDismiss: { [weak self] in
                            self?.finishWithoutDismiss(result: .failure(MiraError.captchaCancelled))
                        }
                    )
                #else
                    self.activeSession = ActiveSession(challenge: challenge)
                #endif
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.finishAndDismiss(result: .failure(CancellationError()))
            }
        }
    }

    public func complete(with solution: CaptchaSolution) {
        finishAndDismiss(result: .success(solution))
    }

    public func cancel() {
        finishAndDismiss(result: .failure(MiraError.captchaCancelled))
    }

    private func finishAndDismiss(result: Result<CaptchaSolution, any Error>) {
        let cont = continuation
        continuation = nil
        activeSession = nil
        #if os(iOS)
            modalPresenter.dismiss {
                cont?.resume(with: result)
            }
        #else
            cont?.resume(with: result)
        #endif
    }

    private func finishWithoutDismiss(result: Result<CaptchaSolution, any Error>) {
        let cont = continuation
        continuation = nil
        activeSession = nil
        cont?.resume(with: result)
    }
}

public struct GeeTestSheetView: View {
    let challenge: CaptchaChallenge
    let onSuccess: (CaptchaSolution) -> Void
    let onCancel: () -> Void

    @State private var reloadToken = UUID()
    @State private var isReady = false
    @State private var errorMessage: String?

    public init(
        challenge: CaptchaChallenge,
        onSuccess: @escaping (CaptchaSolution) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.challenge = challenge
        self.onSuccess = onSuccess
        self.onCancel = onCancel
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                GeeTestWebViewRepresentable(
                    challenge: challenge,
                    reloadToken: reloadToken,
                    onReady: {
                        isReady = true
                        errorMessage = nil
                    },
                    onSuccess: onSuccess,
                    onCancel: onCancel,
                    onError: { message in
                        errorMessage = message
                    }
                )
                .id(reloadToken)

                if let errorMessage {
                    SurfaceCard {
                        VStack(spacing: MiraSpacing.small) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.title2)
                                .foregroundStyle(MiraSemanticColor.warning)
                            Text(.verifyLoadFailed)
                                .font(.headline)
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            Button(.commonRetry) {
                                retryLoad()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(MiraSpacing.large)
                }
            }
            .navigationTitle(.verifyTitleWithContext(challenge.contextTitle))
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(.commonCancel) {
                        onCancel()
                    }
                }
            }
            .task(id: reloadToken) {
                isReady = false
                errorMessage = nil
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled, !isReady, errorMessage == nil {
                    errorMessage = String(localized: .verifyErrorTimeout)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(false)
    }

    private func retryLoad() {
        isReady = false
        errorMessage = nil
        reloadToken = UUID()
    }
}

// MARK: - 跨平台 WKWebView 桥接实现

#if os(iOS)
    private struct GeeTestWebViewRepresentable: UIViewRepresentable {
        let challenge: CaptchaChallenge
        let reloadToken: UUID
        let onReady: () -> Void
        let onSuccess: (CaptchaSolution) -> Void
        let onCancel: () -> Void
        let onError: (String) -> Void

        func makeCoordinator() -> GeeTestWebCoordinator {
            GeeTestWebCoordinator(
                challenge: challenge,
                onReady: onReady,
                onSuccess: onSuccess,
                onCancel: onCancel,
                onError: onError
            )
        }

        func makeUIView(context: Context) -> WKWebView {
            context.coordinator.makeWebView()
        }

        func updateUIView(_ uiView: WKWebView, context: Context) {}

        static func dismantleUIView(_ uiView: WKWebView, coordinator: GeeTestWebCoordinator) {
            coordinator.teardown(webView: uiView)
        }
    }
#else
    private struct GeeTestWebViewRepresentable: NSViewRepresentable {
        let challenge: CaptchaChallenge
        let reloadToken: UUID
        let onReady: () -> Void
        let onSuccess: (CaptchaSolution) -> Void
        let onCancel: () -> Void
        let onError: (String) -> Void

        func makeCoordinator() -> GeeTestWebCoordinator {
            GeeTestWebCoordinator(
                challenge: challenge,
                onReady: onReady,
                onSuccess: onSuccess,
                onCancel: onCancel,
                onError: onError
            )
        }

        func makeNSView(context: Context) -> WKWebView {
            context.coordinator.makeWebView()
        }

        func updateNSView(_ nsView: WKWebView, context: Context) {}

        static func dismantleNSView(_ nsView: WKWebView, coordinator: GeeTestWebCoordinator) {
            coordinator.teardown(webView: nsView)
        }
    }
#endif

private final class GeeTestWebCoordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    private let challenge: CaptchaChallenge
    private let onReady: () -> Void
    private let onSuccess: (CaptchaSolution) -> Void
    private let onCancel: () -> Void
    private let onError: (String) -> Void

    init(
        challenge: CaptchaChallenge,
        onReady: @escaping () -> Void,
        onSuccess: @escaping (CaptchaSolution) -> Void,
        onCancel: @escaping () -> Void,
        onError: @escaping (String) -> Void
    ) {
        self.challenge = challenge
        self.onReady = onReady
        self.onSuccess = onSuccess
        self.onCancel = onCancel
        self.onError = onError
    }

    func makeWebView() -> WKWebView {
        let contentController = WKUserContentController()
        contentController.add(self, name: "miraCaptcha")

        let config = WKWebViewConfiguration()
        config.userContentController = contentController
        // 极验容器强制非持久化，避免残留第三方跟踪 Cookie。
        config.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        if let htmlURL = Bundle.module.url(forResource: "geetest", withExtension: "html"),
            let template = try? String(contentsOf: htmlURL, encoding: .utf8)
        {
            let loadingText = String(localized: .verifyLoadingMessage)
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            let html = template.replacingOccurrences(of: "__MIRA_LOADING_TEXT__", with: loadingText)
            let baseURL =
                challenge.region == .os
                ? URL(string: "https://act.hoyolab.com")
                : URL(string: "https://act.mihoyo.com")
            webView.loadHTMLString(html, baseURL: baseURL)
        } else {
            onError(String(localized: .verifyErrorResourceMissing))
        }
        return webView
    }

    func teardown(webView: WKWebView) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "miraCaptcha")
        webView.navigationDelegate = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let configJSON = buildConfigJSON() else {
            onError(String(localized: .verifyErrorEncoding))
            return
        }
        webView.evaluateJavaScript("window.startCaptcha(\(configJSON));") { _, error in
            if let error {
                MiraLog.risk.error("Failed to start captcha JS: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let body = message.body as? [String: Any],
            let event = body["event"] as? String
        else {
            return
        }

        switch event {
        case "ready":
            onReady()
        case "closed":
            onCancel()
        case "error":
            let msg = body["message"] as? String ?? String(localized: .verifyErrorGeneric)
            MiraLog.risk.error("GeeTest JS error: \(msg, privacy: .public)")
            onError(msg)
        case "success":
            guard let rawResult = body["result"] as? String,
                let solution = parseSolution(rawResultJSON: rawResult)
            else {
                onError(String(localized: .verifyErrorParseFailed))
                return
            }
            onSuccess(solution)
        default:
            break
        }
    }

    private func buildConfigJSON() -> String? {
        let isChinese = Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") ?? true
        let captchaLang =
            challenge.version == .v4
            ? (isChinese ? "zho" : "eng")
            : (isChinese ? "zh-cn" : "en")
        var payload: [String: Any] = [
            "version": challenge.version.rawValue,
            "lang": captchaLang,
        ]
        if let gt = challenge.gt {
            payload["gt"] = gt
        }
        if let token = challenge.challenge {
            payload["challenge"] = token
        }
        if let captchaID = challenge.captchaID {
            payload["captchaId"] = captchaID
        }
        if let riskType = challenge.riskType {
            payload["riskType"] = riskType
        }
        if let userInfo = challenge.userInfo {
            payload["userInfo"] = userInfo
        }
        if challenge.region == .os, challenge.version == .v4 {
            // OS 官方原生私有极验节点，提升海外地区加载稳定性。
            payload["apiServers"] = ["gcaptcha4.captchami.com", "gcaptcha4.geetest.com"]
            payload["staticServers"] = ["static.captchami.com", "static.geetest.com"]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else {
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }

    private func parseSolution(rawResultJSON: String) -> CaptchaSolution? {
        guard let data = rawResultJSON.data(using: .utf8),
            let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }
        return CaptchaSolution(
            rawResultJSON: rawResultJSON,
            geetestChallenge: dict["geetest_challenge"] as? String,
            geetestValidate: dict["geetest_validate"] as? String,
            geetestSeccode: dict["geetest_seccode"] as? String,
            lotNumber: dict["lot_number"] as? String,
            passToken: dict["pass_token"] as? String,
            genTime: dict["gen_time"] as? String,
            captchaOutput: dict["captcha_output"] as? String
        )
    }
}
