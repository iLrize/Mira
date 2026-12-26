import MiraDomain
import MiraUI
import SwiftUI

public struct DeviceTemplatesView: View {
    let templates: [DeviceTemplate]
    let onSaveTemplate: @MainActor (DeviceTemplate) async -> Void
    let onDeleteTemplate: @MainActor (UUID) async -> Void

    @State private var showingNewTemplate = false
    @State private var editingTemplate: DeviceTemplate?
    @State private var pendingDeleteTemplate: DeviceTemplate?

    public init(
        templates: [DeviceTemplate],
        onSaveTemplate: @escaping @MainActor (DeviceTemplate) async -> Void,
        onDeleteTemplate: @escaping @MainActor (UUID) async -> Void = { _ in }
    ) {
        self.templates = templates
        self.onSaveTemplate = onSaveTemplate
        self.onDeleteTemplate = onDeleteTemplate
    }

    public var body: some View {
        Form {
            Section {
                ForEach(templates) { template in
                    if template.isPreset {
                        templateRow(template)
                    } else {
                        Button {
                            editingTemplate = template
                        } label: {
                            HStack {
                                templateRow(template)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingDeleteTemplate = template
                            } label: {
                                Label(.commonDelete, systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text(.templateListHeader)
            } footer: {
                Text(.templateListFooter)
            }

            Section {
                Button(.templateEditorTitleCreate) {
                    showingNewTemplate = true
                }
            }
        }
        .navigationTitle(.templateListTitle)
        .sheet(isPresented: $showingNewTemplate) {
            DeviceTemplateEditorSheet { template in
                Task {
                    await onSaveTemplate(template)
                }
            }
        }
        .sheet(item: $editingTemplate) { template in
            DeviceTemplateEditorSheet(
                existing: template,
                onSave: { updated in
                    Task {
                        await onSaveTemplate(updated)
                    }
                },
                onDelete: {
                    Task {
                        await onDeleteTemplate(template.id)
                    }
                }
            )
        }
        .alert(
            String(localized: .templateDeleteConfirmTitle),
            isPresented: Binding(
                get: { pendingDeleteTemplate != nil },
                set: { if !$0 { pendingDeleteTemplate = nil } }
            ),
            presenting: pendingDeleteTemplate
        ) { template in
            Button(.commonCancel, role: .cancel) {
                pendingDeleteTemplate = nil
            }
            Button(.commonDelete, role: .destructive) {
                let id = template.id
                pendingDeleteTemplate = nil
                Task {
                    await onDeleteTemplate(id)
                }
            }
        } message: { template in
            Text(.templateListDeleteMessage(DomainDisplayFormatter.deviceTemplateName(template)))
        }
    }

    private func templateRow(_ template: DeviceTemplate) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(DomainDisplayFormatter.deviceTemplateName(template))
                    .foregroundStyle(.primary)
                Text(.templateListSubtitle(template.deviceModel, template.sysVersion))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if template.isPreset {
                StatusBadge(String(localized: .templateListPresetBadge), tone: .neutral)
            }
        }
    }
}
