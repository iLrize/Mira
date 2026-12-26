import Foundation
import MiraDomain
import MiraUI
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

/// 设备模板 `ext_fields` 编辑器，支持逐项覆写、还原及 JSON 批量导入导出。
public struct ExtFieldsOverrideEditorView: View {
    let platform: DevicePlatform
    let deviceName: String
    let deviceModel: String
    let sysVersion: String
    @Binding var overrides: [String: String]

    @State private var searchText = ""
    @State private var showingJSONImport = false
    @State private var jsonImportInput = ""
    @State private var jsonImportError: String?
    @State private var copiedNotice = false

    public init(
        platform: DevicePlatform,
        deviceName: String,
        deviceModel: String,
        sysVersion: String,
        overrides: Binding<[String: String]>
    ) {
        self.platform = platform
        self.deviceName = deviceName
        self.deviceModel = deviceModel
        self.sysVersion = sysVersion
        self._overrides = overrides
    }

    private var descriptors: [ExtFieldDescriptor] {
        AccountService.defaultExtFieldDescriptors(
            for: platform,
            deviceName: deviceName,
            deviceModel: deviceModel,
            sysVersion: sysVersion
        )
    }

    private var extraCustomKeys: [String] {
        let builtInKeys = Set(descriptors.map(\.key))
        return overrides.keys.filter { !builtInKeys.contains($0) }.sorted()
    }

    private var filteredDescriptors: [ExtFieldDescriptor] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return descriptors }
        return descriptors.filter {
            $0.key.localizedCaseInsensitiveContains(trimmed)
                || $0.defaultValue.localizedCaseInsensitiveContains(trimmed)
                || (overrides[$0.key]?.localizedCaseInsensitiveContains(trimmed) ?? false)
        }
    }

    public var body: some View {
        Form {
            Section {
                Button(.extfieldsImportJsonAction) {
                    jsonImportInput = buildCurrentJSON()
                    jsonImportError = nil
                    showingJSONImport = true
                }

                #if canImport(UIKit)
                    Button(
                        copiedNotice
                            ? String(localized: .extfieldsCopiedToast) : String(localized: .extfieldsCopyJsonAction)
                    ) {
                        UIPasteboard.general.string = buildCurrentJSON()
                        copiedNotice = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            copiedNotice = false
                        }
                    }
                #endif

                if !overrides.isEmpty {
                    Button(.extfieldsClearAll(overrides.count), role: .destructive) {
                        overrides.removeAll()
                    }
                }
            } footer: {
                Text(
                    platform == .ios
                        ? String(localized: .extfieldsFooterIos(descriptors.count))
                        : String(localized: .extfieldsFooterAndroid(descriptors.count))
                )
            }

            if !extraCustomKeys.isEmpty {
                Section(.extfieldsExtraSection) {
                    ForEach(extraCustomKeys, id: \.self) { key in
                        fieldRow(key: key, defaultValue: "", expectsInteger: false)
                    }
                }
            }

            Section(.extfieldsPlatformSection(filteredDescriptors.count, descriptors.count)) {
                ForEach(filteredDescriptors) { item in
                    fieldRow(
                        key: item.key,
                        defaultValue: item.defaultValue,
                        expectsInteger: item.expectsInteger
                    )
                }
            }
        }
        .navigationTitle(.extfieldsTitle)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .searchable(text: $searchText, prompt: String(localized: .extfieldsSearchPrompt))
        .sheet(isPresented: $showingJSONImport) {
            NavigationStack {
                Form {
                    Section {
                        TextEditor(text: $jsonImportInput)
                            .font(.caption.monospaced())
                            .frame(minHeight: 240)
                    } header: {
                        Text(.extfieldsImportHeader)
                    } footer: {
                        Text(.extfieldsImportFooter)
                    }

                    if let jsonImportError {
                        Section {
                            Text(jsonImportError)
                                .font(.footnote)
                                .foregroundStyle(MiraSemanticColor.error)
                        }
                    }
                }
                .navigationTitle(.extfieldsImportTitle)
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(.commonCancel) { showingJSONImport = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(.commonApply) {
                            applyImportedJSON()
                        }
                    }
                }
            }
        }
    }

    private func fieldRow(key: String, defaultValue: String, expectsInteger: Bool) -> some View {
        let isOverridden = overrides[key] != nil
        let binding = Binding<String>(
            get: { overrides[key] ?? defaultValue },
            set: { newValue in
                if newValue == defaultValue {
                    overrides.removeValue(forKey: key)
                } else {
                    overrides[key] = newValue
                }
            }
        )

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(key)
                    .font(.caption.monospaced().weight(isOverridden ? .semibold : .regular))
                    .foregroundStyle(isOverridden ? MiraSemanticColor.accent : .secondary)
                if expectsInteger {
                    Text(verbatim: "Int")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if isOverridden {
                    Button(.commonReset) {
                        overrides.removeValue(forKey: key)
                    }
                    .font(.caption2)
                    .buttonStyle(.borderless)
                }
            }

            TextField(defaultValue.isEmpty ? String(localized: .commonEmpty) : defaultValue, text: binding)
                .font(.caption.monospaced())
                #if os(iOS)
                    .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
        }
        .padding(.vertical, 2)
    }

    private func buildCurrentJSON() -> String {
        var merged: [String: String] = [:]
        for item in descriptors {
            merged[item.key] = overrides[item.key] ?? item.defaultValue
        }
        for (key, value) in overrides {
            merged[key] = value
        }
        guard let data = try? JSONSerialization.data(withJSONObject: merged, options: [.prettyPrinted, .sortedKeys])
        else {
            return "{}"
        }
        return String(decoding: data, as: UTF8.self)
    }

    private func applyImportedJSON() {
        do {
            let parsed = try AccountService.parseExtFieldsJSON(jsonImportInput)
            let defaultsByKey = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.key, $0.defaultValue) })
            var nextOverrides = overrides
            for (key, value) in parsed {
                if defaultsByKey[key] == value {
                    nextOverrides.removeValue(forKey: key)
                } else {
                    nextOverrides[key] = value
                }
            }
            overrides = nextOverrides
            jsonImportError = nil
            showingJSONImport = false
        } catch {
            jsonImportError = String(localized: .extfieldsImportError)
        }
    }
}
