import Foundation
import MiraDomain
import MiraUI
import SwiftUI

public struct AccountDetailView: View {
    let session: AccountSession
    let roles: [GameRole]
    let templates: [DeviceTemplate]
    let authService: AccountAuthService
    let accountService: AccountService
    let onRefreshRoles: @MainActor () async -> Void
    let onUpdateAlias: @MainActor (String?) async -> Void
    let onReissueFingerprint: @MainActor () async -> Void
    let onApplyTemplate: @MainActor (DeviceTemplate) async -> Void
    let onRemoveAccount: @MainActor () async -> Void
    let onUpgraded: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isRefreshingRoles = false
    @State private var showingUpgradeQR = false
    @State private var showingRemoveConfirm = false
    @State private var showingAliasEditor = false
    @State private var aliasDraft = ""

    public init(
        session: AccountSession,
        roles: [GameRole],
        templates: [DeviceTemplate],
        authService: AccountAuthService,
        accountService: AccountService,
        onRefreshRoles: @escaping @MainActor () async -> Void,
        onUpdateAlias: @escaping @MainActor (String?) async -> Void,
        onReissueFingerprint: @escaping @MainActor () async -> Void,
        onApplyTemplate: @escaping @MainActor (DeviceTemplate) async -> Void,
        onRemoveAccount: @escaping @MainActor () async -> Void,
        onUpgraded: @escaping @MainActor () async -> Void
    ) {
        self.session = session
        self.roles = roles
        self.templates = templates
        self.authService = authService
        self.accountService = accountService
        self.onRefreshRoles = onRefreshRoles
        self.onUpdateAlias = onUpdateAlias
        self.onReissueFingerprint = onReissueFingerprint
        self.onApplyTemplate = onApplyTemplate
        self.onRemoveAccount = onRemoveAccount
        self.onUpgraded = onUpgraded
    }

    public var body: some View {
        Form {
            passportSection
            rolesSection
            deviceSection
            dangerSection
        }
        .navigationTitle(session.effectiveDisplayName)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert(String(localized: .accountRenameTitle), isPresented: $showingAliasEditor) {
            TextField(session.displayName, text: $aliasDraft)
            Button(.commonCancel, role: .cancel) {}
            if session.customAlias != nil {
                Button(.accountRenameReset) {
                    Task { await onUpdateAlias(nil) }
                }
            }
            Button(.commonSave) {
                let value = aliasDraft
                Task { await onUpdateAlias(value) }
            }
        } message: {
            Text(.accountRenameMessage)
        }
        .alert(String(localized: .accountRemoveConfirmTitle), isPresented: $showingRemoveConfirm) {
            Button(.commonCancel, role: .cancel) {}
            Button(.accountRemoveConfirmAction, role: .destructive) {
                Task {
                    await onRemoveAccount()
                    dismiss()
                }
            }
        } message: {
            Text(.accountRemoveConfirmMessage)
        }
        .sheet(isPresented: $showingUpgradeQR) {
            NavigationStack {
                QRLoginFlowView(
                    authService: authService,
                    onAuthenticated: { credentials in
                        _ = try await accountService.completeLogin(credentials)
                        await onUpgraded()
                        await MainActor.run { showingUpgradeQR = false }
                    },
                    onCancel: { showingUpgradeQR = false }
                )
            }
        }
    }

    private var passportSection: some View {
        Section {
            Button {
                aliasDraft = session.customAlias ?? ""
                showingAliasEditor = true
            } label: {
                LabeledContent(String(localized: .accountDetailName)) {
                    HStack(spacing: 6) {
                        Text(session.effectiveDisplayName)
                            .foregroundStyle(.secondary)
                        Image(systemName: "pencil")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)

            LabeledContent(String(localized: .accountDetailRegion), value: formattedRegionText)
            LabeledContent(
                String(localized: .accountDetailAuthTier),
                value: session.credentialTier == .fullSToken
                    ? String(localized: .accountTierFull) : String(localized: .accountTierWeb))

            if session.region == .cn && session.credentialTier == .webCookieOnly {
                Button(.accountDetailUpgradeQr) {
                    showingUpgradeQR = true
                }
            }

            NavigationLink(String(localized: .accountDetailViewCredentials)) {
                AccountCredentialsView(session: session)
            }
        } header: {
            Text(.accountDetailStatusHeader)
        } footer: {
            if session.credentialTier == .webCookieOnly {
                Text(
                    session.region == .cn
                        ? String(localized: .accountDetailWebFooterCn)
                        : String(localized: .accountDetailWebFooterOs)
                )
            }
        }
    }

    private var rolesSection: some View {
        Section {
            if roles.isEmpty {
                Text(.accountDetailRolesEmpty)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(roles) { role in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: "\(DomainDisplayFormatter.gameName(role.game)) · \(role.nickname)")
                                .font(.body)
                            Text(verbatim: "\(role.regionName) · \(role.uid)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .miraMonospacedMetric()
                        }
                        Spacer()
                        Text(verbatim: "Lv.\(role.level)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    }
                }
            }
            Button {
                guard !isRefreshingRoles else { return }
                isRefreshingRoles = true
                Task {
                    defer { isRefreshingRoles = false }
                    await onRefreshRoles()
                }
            } label: {
                HStack {
                    Text(.accountDetailRolesRefresh)
                    if isRefreshingRoles {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(isRefreshingRoles)
        } header: {
            Text(.accountDetailRolesHeader)
        }
    }

    private var deviceSection: some View {
        Section(.accountDetailDeviceIdentity) {
            NavigationLink {
                AccountDeviceView(
                    session: session,
                    templates: templates,
                    onReissueFingerprint: onReissueFingerprint,
                    onApplyTemplate: onApplyTemplate
                )
            } label: {
                LabeledContent(currentTemplateTitle, value: fpStatusShortText)
            }
        }
    }

    private var dangerSection: some View {
        Section {
            Button(.accountDetailRemoveAction, role: .destructive) {
                showingRemoveConfirm = true
            }
        } footer: {
            Text(.accountDetailRemoveFooter)
        }
    }

    private var currentTemplateTitle: String {
        if let matched = templates.first(where: { $0.id == session.deviceState.templateID }) {
            return DomainDisplayFormatter.deviceTemplateName(matched)
        }
        return session.deviceState.deviceModel
    }

    private var formattedRegionText: String {
        let base = DomainDisplayFormatter.regionName(session.region)
        if let passportRegion = session.regionContext.osPassportRegion {
            return "\(base) · \(passportRegion.rawValue)"
        }
        return base
    }

    private var fpStatusShortText: String {
        switch session.deviceState.fpStatus {
        case .issued: String(localized: .deviceFpStatusIssued)
        case .manualOverride: String(localized: .deviceFpStatusManual)
        case .fallbackFailed: String(localized: .deviceFpStatusFailed)
        case .unissued: String(localized: .deviceFpStatusPending)
        }
    }
}
