import MiraDomain
import MiraUI
import SwiftUI

/// 0 账号欢迎页：展示应用标识、可选存储异常诊断、添加账号与演示模式入口。
struct WelcomeView: View {
    let startupError: MiraError?
    let onAddAccount: () -> Void
    let onEnterDemoMode: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: MiraSpacing.large) {
                Spacer()

                VStack(spacing: MiraSpacing.small) {
                    Image(.appBrandMark)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                        .accessibilityHidden(true)
                    Text(verbatim: "Mira")
                        .font(.largeTitle.weight(.bold))
                    Text(.welcomeTagline)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, MiraSpacing.large)

                if let startupError {
                    let presentation = ErrorPresentationMapper.map(startupError)
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(presentation.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MiraSemanticColor.error)
                            Text(presentation.message)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Text(.welcomeDiagnosticCode(startupError.diagnosticCode))
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, MiraSpacing.large)
                }

                VStack(spacing: MiraSpacing.small) {
                    Button(action: onAddAccount) {
                        Text(.settingsAccountsAdd)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button(action: onEnterDemoMode) {
                        Text(.welcomeEnterDemo)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(.horizontal, MiraSpacing.large)

                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MiraSurface.canvas)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(String(localized: .settingsDiagnostics)) {
                        DiagnosticsView()
                    }
                    .font(.footnote)
                }
            }
        }
    }
}
