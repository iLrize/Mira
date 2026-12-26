import Foundation
import MiraDomain
import MiraUI
import SwiftUI
import WebKit

/// 官方网页登录流：使用非持久化 `WKWebsiteDataStore` 隔离多账号 Cookie，验活后存为 `webCookieOnly`。
public struct WebLoginFlowView: View {
    let region: AccountRegion
    let authService: AccountAuthService
    let onAuthenticated: @Sendable (AuthenticatedCredentials) async throws -> Void
    let onCancel: () -> Void

    @State private var dataStore: WKWebsiteDataStore
    @State private var page: WebPage
    @State private var isChecking = false
    @State private var errorPresentation: ErrorPresentation?

    public init(
        region: AccountRegion,
        authService: AccountAuthService,
        onAuthenticated: @escaping @Sendable (AuthenticatedCredentials) async throws -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.region = region
        self.authService = authService
        self.onAuthenticated = onAuthenticated
        self.onCancel = onCancel

        let isolatedStore = WKWebsiteDataStore.nonPersistent()
        var config = WebPage.Configuration()
        config.websiteDataStore = isolatedStore
        let webPage = WebPage(configuration: config)
        self._dataStore = State(initialValue: isolatedStore)
        self._page = State(initialValue: webPage)
    }

    public var body: some View {
        VStack(spacing: 0) {
            if let errorPresentation {
                HStack {
                    Text(errorPresentation.message)
                        .font(.footnote)
                        .foregroundStyle(MiraSemanticColor.error)
                    Spacer()
                }
                .padding(.horizontal, MiraSpacing.medium)
                .padding(.vertical, 8)
                .background(MiraSurface.elevated)
            }

            WebView(page)
        }
        .navigationTitle(region == .cn ? String(localized: .loginWebTitleCn) : String(localized: .loginWebTitleOs))
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(.commonCancel, action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    detectAndFinish()
                } label: {
                    if isChecking {
                        ProgressView()
                    } else {
                        Text(.loginWebFinish)
                    }
                }
                .disabled(isChecking)
            }
        }
        .task {
            let entryURL =
                region == .cn
                ? URL(string: "https://user.mihoyo.com/")
                : URL(string: "https://account.hoyoverse.com/")
            if let entryURL {
                page.load(URLRequest(url: entryURL))
            }
        }
    }

    private func detectAndFinish() {
        isChecking = true
        errorPresentation = nil
        Task {
            defer { isChecking = false }
            do {
                let cookies = await dataStore.httpCookieStore.allCookies()
                let credentials = try await authService.verifyWebCookies(region: region, cookies: cookies)
                try await onAuthenticated(credentials)
            } catch is CancellationError {
                return
            } catch {
                errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }
}
