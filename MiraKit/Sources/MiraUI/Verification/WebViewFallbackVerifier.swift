import Foundation
import MiraDomain
import SwiftUI
import WebKit

/// 官方网页二验兜底协调器：CN 走 URL Query，OS 走 Porte JSBridge，iOS 经 `TopMostModalPresenter` 叠加弹出。
@MainActor
@Observable
public final class WebViewFallbackVerifier: IdentityVerifying {
    public struct ActiveVerification: Identifiable {
        public let id = UUID()
        public let request: VerificationRequest
        public let url: URL
    }

    /// macOS `.sheet` 绑定；iOS 走 `TopMostModalPresenter`。
    public var activeVerification: ActiveVerification?
    private var continuation: CheckedContinuation<VerificationOutcome, any Error>?
    #if os(iOS)
        private let modalPresenter = TopMostModalPresenter()
    #endif

    public init() {}

    public func verify(_ request: VerificationRequest) async throws -> VerificationOutcome {
        guard let url = resolveVerificationURL(for: request) else {
            throw MiraError.verificationCancelled
        }
        if let existing = continuation {
            existing.resume(returning: .cancelled)
            continuation = nil
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                self.continuation = cont
                #if os(iOS)
                    modalPresenter.present(
                        detents: .large,
                        content: {
                            SecurityVerificationSheetView(request: request, url: url) { [weak self] outcome in
                                self?.finish(outcome: outcome)
                            }
                        },
                        onInteractiveDismiss: { [weak self] in
                            self?.finishWithoutDismiss(outcome: .cancelled)
                        }
                    )
                #else
                    self.activeVerification = ActiveVerification(request: request, url: url)
                #endif
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.finish(outcome: .cancelled)
            }
        }
    }

    public func finish(outcome: VerificationOutcome) {
        let cont = continuation
        continuation = nil
        activeVerification = nil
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
        activeVerification = nil
        cont?.resume(returning: outcome)
    }

    private func resolveVerificationURL(for request: VerificationRequest) -> URL? {
        if let explicit = request.fallbackURL {
            return explicit
        }
        let clientType = request.ephemeralSession?.deviceState.platform.rawValue ?? "1"
        if request.region == .cn {
            let bundle = BundledProtocolConfig.cnBundle
            var components = URLComponents(string: "https://user.mihoyo.com/login-platform/mobile.html")
            components?.queryItems = [
                URLQueryItem(name: "action_ticket", value: request.actionTicket),
                URLQueryItem(name: "action_type", value: request.actionType),
                URLQueryItem(name: "client_type", value: clientType),
                URLQueryItem(name: "game_biz", value: "bbs_cn"),
                URLQueryItem(name: "app_id", value: bundle.porteAppID),
                URLQueryItem(name: "app_version", value: bundle.appVersion),
                URLQueryItem(name: "layout", value: "2"),
            ]
            components?.fragment = "/security-verification"
            return components?.url
        }

        let bundle = BundledProtocolConfig.osBundle
        let lang = MiHoYoAPILang.apiLang(for: .os)
        var components = URLComponents(string: "https://account.hoyoverse.com/login-platform/mobile.html")
        components?.queryItems = [
            URLQueryItem(name: "lang", value: lang),
            URLQueryItem(name: "app_id", value: bundle.porteAppID),
            URLQueryItem(name: "app_version", value: bundle.appVersion),
            URLQueryItem(name: "client_type", value: clientType),
            URLQueryItem(name: "game_biz", value: "bbs_oversea"),
            URLQueryItem(name: "sdk_version", value: "2.56.0"),
            URLQueryItem(name: "layout", value: "2"),
        ]
        components?.fragment = "/security-verification"
        return components?.url
    }
}

public struct SecurityVerificationSheetView: View {
    let request: VerificationRequest
    let url: URL
    let onComplete: (VerificationOutcome) -> Void

    public init(request: VerificationRequest, url: URL, onComplete: @escaping (VerificationOutcome) -> Void) {
        self.request = request
        self.url = url
        self.onComplete = onComplete
    }

    public var body: some View {
        NavigationStack {
            SecurityVerificationWebView(request: request, url: url, onComplete: onComplete)
                .navigationTitle(.verifyIdentityTitle)
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(.commonCancel) {
                            onComplete(.cancelled)
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(.commonDone) {
                            onComplete(.verified)
                        }
                    }
                }
        }
        .presentationDetents([.large])
    }
}

#if os(iOS)
    private struct SecurityVerificationWebView: UIViewRepresentable {
        let request: VerificationRequest
        let url: URL
        let onComplete: (VerificationOutcome) -> Void

        func makeCoordinator() -> SecurityVerificationCoordinator {
            SecurityVerificationCoordinator(request: request, onComplete: onComplete)
        }

        func makeUIView(context: Context) -> WKWebView {
            context.coordinator.makeWebView(url: url)
        }

        func updateUIView(_ uiView: WKWebView, context: Context) {}

        static func dismantleUIView(_ uiView: WKWebView, coordinator: SecurityVerificationCoordinator) {
            coordinator.teardown(webView: uiView)
        }
    }
#else
    private struct SecurityVerificationWebView: NSViewRepresentable {
        let request: VerificationRequest
        let url: URL
        let onComplete: (VerificationOutcome) -> Void

        func makeCoordinator() -> SecurityVerificationCoordinator {
            SecurityVerificationCoordinator(request: request, onComplete: onComplete)
        }

        func makeNSView(context: Context) -> WKWebView {
            context.coordinator.makeWebView(url: url)
        }

        func updateNSView(_ nsView: WKWebView, context: Context) {}

        static func dismantleNSView(_ nsView: WKWebView, coordinator: SecurityVerificationCoordinator) {
            coordinator.teardown(webView: nsView)
        }
    }
#endif

private final class SecurityVerificationCoordinator: NSObject, WKScriptMessageHandler {
    private let request: VerificationRequest
    private let onComplete: (VerificationOutcome) -> Void
    private weak var webView: WKWebView?
    private var didComplete = false

    init(request: VerificationRequest, onComplete: @escaping (VerificationOutcome) -> Void) {
        self.request = request
        self.onComplete = onComplete
    }

    func makeWebView(url: URL) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(self, name: "miraVerifyBridge")

        // 注入 Porte 账号容器 JSBridge（同时兼容 CN `PorteJsBridge`、OS `JsBridge` 与 iOS `webkit.messageHandlers`）。
        let bridgeScript = WKUserScript(
            source: """
                (function() {
                  function dispatch(raw) {
                    try {
                      var parsed = (typeof raw === 'string') ? JSON.parse(raw) : raw;
                      window.webkit.messageHandlers.miraVerifyBridge.postMessage(parsed);
                    } catch (e) {}
                  }
                  var bridgeObj = {
                    postMessage: dispatch,
                    verifyCallback: function(payload) {
                      dispatch({ type: 'verifyCallback', data: payload || {} });
                    },
                    resultCallback: function(payload) {
                      dispatch({ type: 'resultCallback', data: payload || {} });
                    }
                  };
                  window.PorteJsBridge = bridgeObj;
                  window.JsBridge = bridgeObj;
                })();
                """,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        controller.addUserScript(bridgeScript)

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.websiteDataStore = .nonPersistent()

        let webView = WKWebView(frame: .zero, configuration: config)
        self.webView = webView

        if request.region == .os, let passportRegion = request.ephemeralSession?.regionContext.osPassportRegion {
            let cookieStore = config.websiteDataStore.httpCookieStore
            let cookies = [
                HTTPCookie(properties: [
                    .domain: ".hoyoverse.com",
                    .path: "/",
                    .name: "ma_passport_region",
                    .value: passportRegion.rawValue,
                ]),
                HTTPCookie(properties: [
                    .domain: ".hoyoverse.com",
                    .path: "/",
                    .name: "ma_passport_region_enable",
                    .value: "true",
                ]),
            ].compactMap { $0 }
            for cookie in cookies {
                cookieStore.setCookie(cookie)
            }
        }

        webView.load(URLRequest(url: url))
        return webView
    }

    func teardown(webView: WKWebView) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "miraVerifyBridge")
        self.webView = nil
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let dict = message.body as? [String: Any],
            let type = dict["type"] as? String
        else {
            return
        }
        let callbackName = dict["callback"] as? String
        let payload = dict["data"] as? [String: Any] ?? [:]

        switch type {
        case "getActionTicketInfo":
            let data: [String: Any] = [
                "actionTicket": request.actionTicket,
                "actionType": request.actionType,
                "meta": ["trackingInfo": ""],
            ]
            respond(callback: callbackName, retcode: 0, message: "OK", data: data)

        case "getHTTPRequestHeaders":
            respond(callback: callbackName, retcode: 0, message: "OK", data: buildPorteHeaders())

        case "getDeviceFp":
            let fp = request.ephemeralSession?.deviceState.deviceFP ?? ""
            respond(callback: callbackName, retcode: 0, message: "OK", data: ["device_fp": fp])

        case "canIUse":
            let method = payload["method"] as? String ?? ""
            let supportedMethods: Set<String> = [
                "getActionTicketInfo", "getHTTPRequestHeaders", "getDeviceFp",
                "resultCallback", "verifyCallback", "close", "closeWeb",
            ]
            respond(
                callback: callbackName,
                retcode: 0,
                message: "OK",
                data: ["supported": supportedMethods.contains(method)]
            )

        case "verifyCallback", "resultCallback":
            let retcode = parseRetcode(payload["retcode"])
            respond(callback: callbackName, retcode: 0, message: "OK", data: [:])
            if retcode == 0 {
                finishOnce(.verified)
            }

        case "close", "closeWeb":
            respond(callback: callbackName, retcode: 0, message: "OK", data: [:])
            finishOnce(.cancelled)

        default:
            respond(callback: callbackName, retcode: 0, message: "OK", data: [:])
        }
    }

    private func finishOnce(_ outcome: VerificationOutcome) {
        guard !didComplete else {
            return
        }
        didComplete = true
        onComplete(outcome)
    }

    private func parseRetcode(_ value: Any?) -> Int {
        if let intVal = value as? Int {
            return intVal
        }
        if let strVal = value as? String, let parsed = Int(strVal) {
            return parsed
        }
        return 0
    }

    private func respond(callback: String?, retcode: Int, message: String, data: [String: Any]) {
        guard let callback, !callback.isEmpty, let webView else {
            return
        }
        let envelope: [String: Any] = [
            "retcode": retcode,
            "message": message,
            "data": data,
        ]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: envelope),
            let json = String(data: jsonData, encoding: .utf8)
        else {
            return
        }
        let script =
            "if (typeof window[\(jsonQuoted(callback))] === 'function') { window[\(jsonQuoted(callback))](\(json)); }"
        webView.evaluateJavaScript(script)
    }

    private func buildPorteHeaders() -> [String: String] {
        let device = request.ephemeralSession?.deviceState
        let platform = device?.platform ?? .ios
        let bundle = request.region == .cn ? BundledProtocolConfig.cnBundle : BundledProtocolConfig.osBundle
        var headers: [String: String] = [
            "Content-Type": "application/json",
            "x-rpc-app_id": bundle.porteAppID,
            "x-rpc-game_biz": request.region == .cn ? "bbs_cn" : "bbs_oversea",
            "x-rpc-client_type": platform.rawValue,
            "x-rpc-app_version": bundle.appVersion,
            "x-rpc-device_id": device?.porteDeviceID ?? UUID().uuidString.lowercased(),
            "x-rpc-device_name": device?.deviceName ?? "iPhone",
            "x-rpc-device_model": device?.deviceModel ?? "iPhone17,1",
            "x-rpc-lifecycle_id": UUID().uuidString.lowercased(),
        ]
        if let fp = device?.deviceFP, !fp.isEmpty {
            headers["x-rpc-device_fp"] = fp
        }
        if request.region == .cn {
            headers["x-rpc-sdk_version"] = platform == .ios ? "2.51.0" : "2.44.0"
            headers["x-rpc-sys_version"] = device?.sysVersion ?? "26.0"
            headers["x-rpc-account_version"] = "2.20.1"
        } else {
            headers["x-rpc-sdk_version"] = "2.56.0"
            headers["x-rpc-aigis_v4"] = "true"
            headers["x-rpc-domain_redirect"] = "true"
            headers["x-rpc-language"] = MiHoYoAPILang.apiLang(for: .os)
            headers["x-rpc-package_name"] = platform == .ios ? "com.miHoYo.HoYoLAB" : "com.mihoyo.hoyolab"
            if platform == .ios {
                headers["x-rpc-sys_version"] = device?.sysVersion ?? "26.0"
            } else {
                headers["x-rpc-device_os"] = device?.sysVersion ?? "15"
            }
        }
        return headers
    }

    private func jsonQuoted(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value) else {
            return "\"\""
        }
        return String(decoding: data, as: UTF8.self)
    }
}
