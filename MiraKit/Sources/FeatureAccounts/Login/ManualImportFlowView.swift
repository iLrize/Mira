import Foundation
import MiraDomain
import MiraUI
import SwiftUI

public struct ManualImportFlowView: View {
    let region: AccountRegion
    let authService: AccountAuthService
    let onAuthenticated: @Sendable (AuthenticatedCredentials) async throws -> Void
    let onCancel: () -> Void

    @State private var rawInput = ""
    @State private var isVerifying = false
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
    }

    public var body: some View {
        Form {
            Section {
                TextEditor(text: $rawInput)
                    .font(.footnote.monospaced())
                    .frame(minHeight: 140)
            } header: {
                Text(.loginManualInputHeader)
            } footer: {
                Text(
                    String(localized: .loginManualInputFooter)
                )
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
                    verifyAndImport()
                } label: {
                    HStack {
                        Spacer()
                        if isVerifying {
                            ProgressView()
                        } else {
                            Text(.loginManualSubmit)
                        }
                        Spacer()
                    }
                }
                .disabled(isVerifying || rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationTitle(.loginMethodManualTitle)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(.commonCancel, action: onCancel)
            }
        }
    }

    private func verifyAndImport() {
        isVerifying = true
        errorPresentation = nil
        Task {
            defer { isVerifying = false }
            do {
                let credentials = try await authService.verifyManualCredentials(region: region, rawInput: rawInput)
                try await onAuthenticated(credentials)
            } catch is CancellationError {
                return
            } catch {
                errorPresentation = ErrorPresentationMapper.map(error)
            }
        }
    }
}
