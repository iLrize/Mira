import MiraDomain
import MiraUI
import SwiftUI

public struct DeviceTemplateEditorSheet: View {
    let existing: DeviceTemplate?
    let onSave: (DeviceTemplate) -> Void
    let onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var platform: DevicePlatform
    @State private var deviceName: String
    @State private var deviceModel: String
    @State private var sysVersion: String
    @State private var channel: String
    @State private var extFieldsOverrides: [String: String]
    @State private var showingDeleteConfirm = false

    public init(
        existing: DeviceTemplate? = nil,
        onSave: @escaping (DeviceTemplate) -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        self.existing = existing
        self.onSave = onSave
        self.onDelete = onDelete
        self._name = State(initialValue: existing?.name ?? "")
        self._platform = State(initialValue: existing?.platform ?? .ios)
        self._deviceName = State(initialValue: existing?.deviceName ?? "iPhone")
        self._deviceModel = State(initialValue: existing?.deviceModel ?? "iPhone17,1")
        self._sysVersion = State(initialValue: existing?.sysVersion ?? "26.0")
        self._channel = State(
            initialValue: existing?.channel ?? ((existing?.platform ?? .ios) == .ios ? "appstore" : "miyoushe")
        )
        self._extFieldsOverrides = State(initialValue: existing?.extFieldsOverrides ?? [:])
    }

    private var isEditing: Bool {
        existing != nil
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section(.templateEditorInfoHeader) {
                    TextField(.templateEditorNamePlaceholder, text: $name)
                    Picker(.templateEditorPlatform, selection: $platform) {
                        Text(verbatim: "iOS").tag(DevicePlatform.ios)
                        Text(verbatim: "Android").tag(DevicePlatform.android)
                    }
                    .onChange(of: platform) { _, newValue in
                        // 仅新建模式切平台时填充参考机型，编辑模式保留既有参数。
                        guard !isEditing else { return }
                        if newValue == .ios {
                            deviceName = "iPhone"
                            deviceModel = "iPhone17,1"
                            sysVersion = "26.0"
                            channel = "appstore"
                        } else {
                            deviceName = "Pixel 9 Pro"
                            deviceModel = "Pixel 9 Pro"
                            sysVersion = "15"
                            channel = "miyoushe"
                        }
                        extFieldsOverrides.removeAll()
                    }
                }

                Section(.templateEditorHardwareHeader) {
                    TextField(.deviceDetailDeviceName, text: $deviceName)
                    TextField(.deviceDetailDeviceModel, text: $deviceModel)
                    TextField(.deviceDetailOsVersion, text: $sysVersion)
                    TextField(.templateEditorChannelPlaceholder, text: $channel)
                        #if os(iOS)
                            .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                }

                Section {
                    NavigationLink {
                        ExtFieldsOverrideEditorView(
                            platform: platform,
                            deviceName: deviceName,
                            deviceModel: deviceModel,
                            sysVersion: sysVersion,
                            overrides: $extFieldsOverrides
                        )
                    } label: {
                        LabeledContent(
                            String(localized: .templateEditorExtfieldsHeader),
                            value: extFieldsOverrides.isEmpty
                                ? String(localized: .commonDefault)
                                : String(localized: .templateEditorExtfieldsCustomCount(extFieldsOverrides.count))
                        )
                    }
                } footer: {
                    Text(.templateEditorExtfieldsFooter)
                }

                if isEditing, onDelete != nil {
                    Section {
                        Button(.templateEditorDelete, role: .destructive) {
                            showingDeleteConfirm = true
                        }
                    }
                }
            }
            .navigationTitle(
                isEditing ? String(localized: .templateEditorTitleEdit) : String(localized: .templateEditorTitleCreate)
            )
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(.commonCancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(.commonSave) {
                        let resolvedChannel = channel.trimmingCharacters(in: .whitespacesAndNewlines)
                        let template = DeviceTemplate(
                            id: existing?.id ?? UUID(),
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                            platform: platform,
                            isPreset: false,
                            deviceName: deviceName.trimmingCharacters(in: .whitespacesAndNewlines),
                            deviceModel: deviceModel.trimmingCharacters(in: .whitespacesAndNewlines),
                            sysVersion: sysVersion.trimmingCharacters(in: .whitespacesAndNewlines),
                            channel: resolvedChannel.isEmpty
                                ? (platform == .ios ? "appstore" : "miyoushe") : resolvedChannel,
                            extFieldsOverrides: extFieldsOverrides
                        )
                        onSave(template)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert(String(localized: .templateDeleteConfirmTitle), isPresented: $showingDeleteConfirm) {
                Button(.commonCancel, role: .cancel) {}
                Button(.commonDelete, role: .destructive) {
                    onDelete?()
                    dismiss()
                }
            } message: {
                Text(.templateDeleteConfirmMessage)
            }
        }
    }
}
