import MiraDomain
import MiraUI
import SwiftUI

public struct SMSLoginView: View {
    let service: SMSLoginService
    let onAuthenticated: @Sendable (AuthenticatedCredentials) async throws -> Void
    let onCancel: () -> Void

    @State private var areaCode = "+86"
    @State private var mobile = ""
    @State private var code = ""
    @State private var cooldown = 0
    @State private var isSending = false
    @State private var isSubmitting = false
    @State private var errorPresentation: ErrorPresentation?

    public var body: some View {
        Form {
            Section(.authSmsHeader) {
                HStack {
                    TextField("+86", text: $areaCode)
                        .frame(width: 56)
                    TextField(.authSmsPhonePlaceholder, text: $mobile)
                        #if os(iOS)
                            .keyboardType(.phonePad)
                        #endif
                }
                HStack {
                    TextField(.authCodePlaceholder, text: $code)
                        #if os(iOS)
                            .keyboardType(.numberPad)
                        #endif
                    Button(cooldown > 0 ? "\(cooldown)s" : String(localized: .authSmsSendCode)) {
                        sendCode()
                    }
                    .disabled(isSending || cooldown > 0 || mobile.count < 6)
                    .miraMonospacedMetric()
                }
            }

            if let errorPresentation {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(errorPresentation.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MiraSemanticColor.error)
                        Text(errorPresentation.message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button {
                    submit()
                } label: {
                    HStack {
                        Spacer()
                        if isSubmitting {
                            ProgressView()
                        } else {
                            Text(.authSmsSubmit)
                        }
                        Spacer()
                    }
                }
                .disabled(isSubmitting || mobile.count < 6 || code.count < 4)
            }
        }
        .navigationTitle(.authSmsTitle)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(.commonCancel, action: onCancel)
            }
        }
    }

    private func sendCode() {
        isSending = true
        errorPresentation = nil
        Task {
            defer { isSending = false }
            do {
                let seconds = try await service.sendCaptcha(areaCode: areaCode, mobile: mobile)
                cooldown = seconds
                while cooldown > 0 {
                    try await Task.sleep(for: .seconds(1))
                    cooldown -= 1
                }
            } catch is CancellationError {
                return
            } catch {
                errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }

    private func submit() {
        isSubmitting = true
        errorPresentation = nil
        Task {
            defer { isSubmitting = false }
            do {
                let credentials = try await service.submitLogin(areaCode: areaCode, mobile: mobile, code: code)
                try await onAuthenticated(credentials)
            } catch is CancellationError {
                return
            } catch {
                errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }
}
