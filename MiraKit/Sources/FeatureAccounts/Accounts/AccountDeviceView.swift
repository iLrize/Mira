import Foundation
import MiraDomain
import MiraUI
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

public struct AccountDeviceView: View {
    let session: AccountSession
    let templates: [DeviceTemplate]
    let onReissueFingerprint: @MainActor () async -> Void
    let onApplyTemplate: @MainActor (DeviceTemplate) async -> Void

    @State private var isReissuingFP = false
    @State private var pendingTemplateSwitch: DeviceTemplate?
    @State private var toastMessage: String?

    public init(
        session: AccountSession,
        templates: [DeviceTemplate],
        onReissueFingerprint: @escaping @MainActor () async -> Void,
        onApplyTemplate: @escaping @MainActor (DeviceTemplate) async -> Void
    ) {
        self.session = session
        self.templates = templates
        self.onReissueFingerprint = onReissueFingerprint
        self.onApplyTemplate = onApplyTemplate
    }

    private var currentTemplateName: String {
        if let matched = templates.first(where: { $0.id == session.deviceState.templateID }) {
            return DomainDisplayFormatter.deviceTemplateName(matched)
        }
        return String(localized: .deviceTemplateDefaultName)
    }

    public var body: some View {
        Form {
            Section {
                LabeledContent(String(localized: .deviceDetailCurrentTemplate), value: currentTemplateName)
                LabeledContent(
                    String(localized: .deviceDetailPlatform),
                    value: session.deviceState.platform == .ios ? "iOS" : "Android")
                LabeledContent(String(localized: .deviceDetailDeviceName), value: session.deviceState.deviceName)
                LabeledContent(String(localized: .deviceDetailDeviceModel), value: session.deviceState.deviceModel)
                LabeledContent(String(localized: .deviceDetailOsVersion), value: session.deviceState.sysVersion)
                LabeledContent(String(localized: .deviceDetailChannel), value: session.deviceState.channel)
                LabeledContent(String(localized: .deviceDetailIssueStatus)) {
                    fpStatusBadge
                }
                if let updatedAt = session.deviceState.fpUpdatedAt {
                    LabeledContent(
                        String(localized: .deviceDetailIssuedAt),
                        value: updatedAt.formatted(date: .abbreviated, time: .shortened)
                    )
                    .miraMonospacedMetric()
                }
            } header: {
                Text(.deviceDetailProfileHeader)
            }

            Section {
                Button {
                    isReissuingFP = true
                    Task {
                        defer { isReissuingFP = false }
                        await onReissueFingerprint()
                    }
                } label: {
                    HStack {
                        Text(.deviceDetailReissue)
                        if isReissuingFP {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isReissuingFP)

                Menu(String(localized: .deviceDetailSwitchTemplate)) {
                    ForEach(templates) { template in
                        Button(DomainDisplayFormatter.deviceTemplateName(template)) {
                            pendingTemplateSwitch = template
                        }
                    }
                }
            } footer: {
                Text(.deviceDetailStabilityFooter)
            }

            Section(.deviceDetailIdsHeader) {
                copyableRow(title: "device_fp", value: session.deviceState.deviceFP)
                copyableRow(title: "porteDeviceID", value: session.deviceState.porteDeviceID)
                copyableRow(title: "bbsDeviceID", value: session.deviceState.bbsDeviceID)
                copyableRow(title: "seed_id", value: session.deviceState.seedID)
                copyableRow(title: "seed_time", value: session.deviceState.seedTime)
            }
        }
        .miraToast(message: $toastMessage)
        .navigationTitle(.accountDetailDeviceIdentity)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert(
            String(localized: .deviceSwitchConfirmTitle),
            isPresented: Binding(
                get: { pendingTemplateSwitch != nil },
                set: { if !$0 { pendingTemplateSwitch = nil } }
            ),
            presenting: pendingTemplateSwitch
        ) { template in
            Button(.commonCancel, role: .cancel) {
                pendingTemplateSwitch = nil
            }
            Button(.deviceSwitchConfirmAction) {
                pendingTemplateSwitch = nil
                isReissuingFP = true
                Task {
                    defer { isReissuingFP = false }
                    await onApplyTemplate(template)
                }
            }
        } message: { template in
            Text(.deviceSwitchConfirmMessage(DomainDisplayFormatter.deviceTemplateName(template)))
        }
    }

    private func copyableRow(title: String, value: String) -> some View {
        Button {
            #if canImport(UIKit)
                UIPasteboard.general.string = value
            #endif
            toastMessage = String(localized: .accountCopiedItem(title))
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text(value.isEmpty ? "—" : value)
                    .font(.caption.monospaced())
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var fpStatusBadge: some View {
        switch session.deviceState.fpStatus {
        case .issued:
            StatusBadge(String(localized: .deviceFpStatusIssued), tone: .success)
        case .manualOverride:
            StatusBadge(String(localized: .deviceFpStatusManual), tone: .accent)
        case .fallbackFailed:
            StatusBadge(String(localized: .deviceFpStatusFailed), tone: .warning)
        case .unissued:
            StatusBadge(String(localized: .deviceFpStatusPending), tone: .neutral)
        }
    }
}
