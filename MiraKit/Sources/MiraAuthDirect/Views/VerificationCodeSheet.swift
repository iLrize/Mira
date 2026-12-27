import MiraDomain
import MiraUI
import SwiftUI

/// 纯 HTTP 新设备验证码核验 Sheet，按服务端 `verify_method_combinations` 渲染短信/邮箱方式。
public struct VerificationCodeSheet: View {
    let form: HTTPActionTicketVerifier.ActiveForm
    let verifier: HTTPActionTicketVerifier
    let onFinish: (VerificationOutcome) -> Void

    @State private var selectedMethodID: Int
    @State private var hasModifiedMethod = false
    @State private var code = ""
    @State private var cooldown = 0
    @State private var statusNotice: String?
    @State private var isSending = false
    @State private var isVerifying = false
    @State private var errorPresentation: ErrorPresentation?
    @State private var cooldownTask: Task<Void, Never>?

    public init(
        form: HTTPActionTicketVerifier.ActiveForm,
        verifier: HTTPActionTicketVerifier,
        onFinish: @escaping (VerificationOutcome) -> Void
    ) {
        self.form = form
        self.verifier = verifier
        self.onFinish = onFinish
        let preferred = form.supportedMethods.first ?? 2
        self._selectedMethodID = State(initialValue: preferred)
    }

    private var isEmailSelected: Bool {
        selectedMethodID == 2
    }

    public var body: some View {
        NavigationStack {
            Form {
                if form.supportedMethods.count > 1 {
                    Section {
                        Picker(.authVerifyMethodLabel, selection: $selectedMethodID) {
                            ForEach(form.supportedMethods, id: \.self) { method in
                                Text(
                                    method == 2
                                        ? String(localized: .authVerifyChannelEmail)
                                        : String(localized: .authVerifyChannelMobile)
                                ).tag(method)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: selectedMethodID) { _, _ in
                            hasModifiedMethod = false
                            code = ""
                            errorPresentation = nil
                        }
                    }
                }

                Section {
                    if let target = isEmailSelected ? form.info.maskedEmail : form.info.maskedMobile,
                        !target.isEmpty
                    {
                        LabeledContent(
                            isEmailSelected
                                ? String(localized: .authVerifyTargetEmail)
                                : String(localized: .authVerifyTargetMobile), value: target)
                    }
                    HStack {
                        TextField(.authCodePlaceholder, text: $code)
                            #if os(iOS)
                                .keyboardType(.numberPad)
                            #endif
                        Button(cooldown > 0 ? "\(cooldown)s" : String(localized: .authVerifySendCode)) {
                            sendCaptcha()
                        }
                        .disabled(isSending || cooldown > 0)
                        .miraMonospacedMetric()
                    }
                } header: {
                    Text(.authVerifyHeader)
                } footer: {
                    if let statusNotice {
                        Text(statusNotice)
                    }
                }

                if let errorPresentation {
                    Section {
                        Text(errorPresentation.message)
                            .font(.footnote)
                            .foregroundStyle(MiraSemanticColor.error)
                    }
                }

                Section {
                    Button {
                        submitCode()
                    } label: {
                        HStack {
                            Spacer()
                            if isVerifying {
                                ProgressView()
                            } else {
                                Text(.authVerifyConfirm)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isVerifying || code.count < 4)
                }
            }
            .navigationTitle(.authVerifyTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(.commonCancel) {
                        cooldownTask?.cancel()
                        onFinish(.cancelled)
                    }
                }
            }
            .onAppear {
                // 服务端标记 captcha_sent=true 时直接进冷却，避免重发触发 -3206。
                if form.info.captchaSent && cooldown == 0 {
                    statusNotice =
                        isEmailSelected
                        ? String(localized: .authVerifyAutoSentEmail) : String(localized: .authVerifyAutoSentMobile)
                    startCooldown(seconds: 60)
                }
            }
            .onDisappear {
                cooldownTask?.cancel()
            }
        }
        .presentationDetents([.medium])
    }

    private func startCooldown(seconds: Int) {
        cooldownTask?.cancel()
        cooldown = seconds
        cooldownTask = Task {
            while cooldown > 0 && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled && cooldown > 0 {
                    cooldown -= 1
                }
            }
        }
    }

    private func sendCaptcha() {
        isSending = true
        errorPresentation = nil
        Task {
            defer { isSending = false }
            do {
                let needsModify = form.info.needsMethodSelection && !hasModifiedMethod
                try await verifier.sendVerificationCode(
                    form: form,
                    methodID: selectedMethodID,
                    modifyMethodFirst: needsModify
                )
                if needsModify {
                    hasModifiedMethod = true
                }
                statusNotice =
                    isEmailSelected ? String(localized: .authVerifySentEmail) : String(localized: .authVerifySentMobile)
                startCooldown(seconds: 60)
            } catch is CancellationError {
                return
            } catch MiraError.rateLimited {
                statusNotice =
                    isEmailSelected
                    ? String(localized: .authVerifyCooldownEmail)
                    : String(localized: .authVerifyCooldownMobile)
                if cooldown == 0 {
                    startCooldown(seconds: 60)
                }
            } catch {
                errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }

    private func submitCode() {
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedCode.count >= 4 else { return }
        isVerifying = true
        errorPresentation = nil
        Task {
            defer { isVerifying = false }
            do {
                let needsModify = form.info.needsMethodSelection && !hasModifiedMethod
                try await verifier.verifySubmittedCode(
                    form: form,
                    methodID: selectedMethodID,
                    code: trimmedCode,
                    modifyMethodFirst: needsModify
                )
                if needsModify {
                    hasModifiedMethod = true
                }
                cooldownTask?.cancel()
                onFinish(.verified)
            } catch is CancellationError {
                return
            } catch {
                errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }
}
