import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import MiraDomain
import MiraUI
import SwiftUI

/// CN 官方扫码登录流（2s 轮询，120s 过期，产出 `fullSToken`）。
public struct QRLoginFlowView: View {
    let authService: AccountAuthService
    let onAuthenticated: @Sendable (AuthenticatedCredentials) async throws -> Void
    let onCancel: () -> Void

    @State private var qrImage: CGImage?
    @State private var statusText = String(localized: .loginQrGenerating)
    @State private var remainingSeconds = 120
    @State private var isExpiredOrFailed = false
    @State private var reloadToken = UUID()
    @State private var errorPresentation: ErrorPresentation?

    public init(
        authService: AccountAuthService,
        onAuthenticated: @escaping @Sendable (AuthenticatedCredentials) async throws -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.authService = authService
        self.onAuthenticated = onAuthenticated
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(spacing: MiraSpacing.large) {
            Spacer()
            SurfaceCard {
                VStack(spacing: MiraSpacing.medium) {
                    if let qrImage {
                        Image(decorative: qrImage, scale: 1.0)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 210, height: 210)
                            .padding(12)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        ProgressView()
                            .frame(width: 210, height: 210)
                    }

                    Text(statusText)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)

                    if !isExpiredOrFailed && qrImage != nil {
                        Text(.loginQrCountdown(remainingSeconds))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    }

                    if let errorPresentation {
                        Text(errorPresentation.message)
                            .font(.footnote)
                            .foregroundStyle(MiraSemanticColor.error)
                            .multilineTextAlignment(.center)
                    }

                    if isExpiredOrFailed {
                        Button(.loginQrRefresh) {
                            reloadToken = UUID()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, MiraSpacing.large)

            Text(.loginQrHint)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, MiraSpacing.large)
            Spacer()
        }
        .background(MiraSurface.canvas)
        .navigationTitle(.loginQrTitle)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(.commonCancel, action: onCancel)
            }
        }
        .task(id: reloadToken) {
            await runQRLifecycle()
        }
    }

    private func runQRLifecycle() async {
        qrImage = nil
        isExpiredOrFailed = false
        errorPresentation = nil
        statusText = String(localized: .loginQrGenerating)

        do {
            let qrSession = try await authService.createCNQRSession()
            qrImage = await renderQRCode(from: qrSession.ticket.url)
            remainingSeconds = max(qrSession.ticket.remainingSeconds(), 1)
            statusText = String(localized: .loginQrStatusWaiting)

            try await authService.pollCNQRSession(qrSession) { event in
                switch event {
                case .waiting(let seconds):
                    remainingSeconds = seconds
                    statusText = String(localized: .loginQrStatusWaiting)
                case .scanned(let seconds):
                    remainingSeconds = seconds
                    statusText = String(localized: .loginQrStatusScanned)
                case .confirmed(let credentials):
                    statusText = String(localized: .loginQrStatusConfirmed)
                    try await onAuthenticated(credentials)
                case .riskBlocked:
                    isExpiredOrFailed = true
                    statusText = String(localized: .loginQrStatusInvalid)
                case .expired:
                    isExpiredOrFailed = true
                    statusText = String(localized: .loginQrStatusExpired)
                case .cancelledOnDevice:
                    isExpiredOrFailed = true
                    statusText = String(localized: .loginQrStatusCancelled)
                }
            }
        } catch is CancellationError {
            return
        } catch {
            isExpiredOrFailed = true
            statusText = String(localized: .loginQrStatusFailed)
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    /// 显式 `@concurrent` 避免 CoreImage 渲染留在主线程。
    @concurrent
    private nonisolated func renderQRCode(from text: String) async -> CGImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else {
            return nil
        }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        return context.createCGImage(scaled, from: scaled.extent)
    }
}
