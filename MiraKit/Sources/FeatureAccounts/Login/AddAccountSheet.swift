import MiraDomain
import MiraUI
import SwiftUI

public struct AddAccountSheet: View {
    let authService: AccountAuthService
    let extraAuthFlows: [any AuthFlowPresenting]
    let accountService: AccountService
    let initialRegion: AccountRegion
    let onCompleted: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedRegion: AccountRegion

    public init(
        authService: AccountAuthService,
        extraAuthFlows: [any AuthFlowPresenting],
        accountService: AccountService,
        initialRegion: AccountRegion = .cn,
        onCompleted: @escaping @MainActor () -> Void
    ) {
        self.authService = authService
        self.extraAuthFlows = extraAuthFlows
        self.accountService = accountService
        self.initialRegion = initialRegion
        self.onCompleted = onCompleted
        self._selectedRegion = State(initialValue: initialRegion)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(.loginRegionHeader, selection: $selectedRegion) {
                        Text(.loginRegionCn).tag(AccountRegion.cn)
                        Text(.loginRegionOs).tag(AccountRegion.os)
                    }
                    .pickerStyle(.segmented)
                }

                Section(.loginMethodsHeader) {
                    if selectedRegion == .cn {
                        NavigationLink {
                            QRLoginFlowView(
                                authService: authService,
                                onAuthenticated: handleAuthenticated,
                                onCancel: { dismiss() }
                            )
                        } label: {
                            methodRow(
                                title: String(localized: .loginMethodQrTitle),
                                subtitle: String(localized: .loginMethodQrSubtitle),
                                systemImage: "qrcode.viewfinder"
                            )
                        }
                    }

                    NavigationLink {
                        WebLoginFlowView(
                            region: selectedRegion,
                            authService: authService,
                            onAuthenticated: handleAuthenticated,
                            onCancel: { dismiss() }
                        )
                    } label: {
                        methodRow(
                            title: String(localized: .loginMethodWebTitle),
                            subtitle: String(localized: .loginMethodWebSubtitle),
                            systemImage: "globe"
                        )
                    }

                    NavigationLink {
                        ManualImportFlowView(
                            region: selectedRegion,
                            authService: authService,
                            onAuthenticated: handleAuthenticated,
                            onCancel: { dismiss() }
                        )
                    } label: {
                        methodRow(
                            title: String(localized: .loginMethodManualTitle),
                            subtitle: String(localized: .loginMethodManualSubtitle),
                            systemImage: "doc.on.clipboard"
                        )
                    }

                    let directFlows = extraAuthFlows.filter { $0.descriptor.supportedRegions.contains(selectedRegion) }
                    ForEach(directFlows, id: \.descriptor.id) { flow in
                        NavigationLink {
                            flow.makeView(
                                region: selectedRegion,
                                onAuthenticated: handleAuthenticated,
                                onCancel: { dismiss() }
                            )
                        } label: {
                            methodRow(
                                title: flow.displayTitle,
                                subtitle: flow.subtitle,
                                systemImage: flow.systemImage
                            )
                        }
                    }
                }
            }
            .navigationTitle(.loginSheetTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(.commonClose) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func methodRow(title: String, subtitle: String, systemImage: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(MiraSemanticColor.accent)
        }
    }

    private func handleAuthenticated(_ credentials: AuthenticatedCredentials) async throws {
        _ = try await accountService.completeLogin(credentials)
        await MainActor.run {
            onCompleted()
            dismiss()
        }
    }
}
