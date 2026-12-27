import MiraDomain
import MiraUI
import SwiftUI

public struct PasswordLoginView: View {
    let region: AccountRegion
    let service: PasswordLoginService
    let onAuthenticated: @Sendable (AuthenticatedCredentials) async throws -> Void
    let onCancel: () -> Void

    @State private var account = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var errorPresentation: ErrorPresentation?

    public var body: some View {
        Form {
            Section {
                TextField(
                    region == .cn
                        ? String(localized: .authPasswordAccountCn) : String(localized: .authPasswordAccountOs),
                    text: $account
                )
                #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                #endif
                .autocorrectionDisabled()
                SecureField(.authPasswordField, text: $password)
            } header: {
                Text(
                    region == .cn ? String(localized: .authPasswordHeaderCn) : String(localized: .authPasswordHeaderOs))
            } footer: {
                Text(.authPasswordFooter)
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
                            Text(.authPasswordSubmit)
                        }
                        Spacer()
                    }
                }
                .disabled(isSubmitting || account.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
            }
        }
        .navigationTitle(
            region == .cn ? String(localized: .authPasswordTitleCn) : String(localized: .authPasswordTitleOs)
        )
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(.commonCancel, action: onCancel)
            }
        }
    }

    private func submit() {
        isSubmitting = true
        errorPresentation = nil
        Task {
            defer { isSubmitting = false }
            do {
                let credentials = try await service.login(
                    region: region,
                    account: account.trimmingCharacters(in: .whitespacesAndNewlines),
                    password: password
                )
                try await onAuthenticated(credentials)
            } catch is CancellationError {
                return
            } catch {
                errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }
}
