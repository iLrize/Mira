import Foundation
import MiraDomain
import MiraUI
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

/// 基于 `OSLogStore` 的当前进程诊断日志查看与导出页。
struct DiagnosticsView: View {
    private enum FilterOption: String, CaseIterable, Identifiable {
        case all
        case errorsOnly
        case network
        case auth
        case ledger
        case checkin
        case storage

        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .all: .diagnosticsFilterAll
            case .errorsOnly: .diagnosticsFilterErrors
            case .network: .diagnosticsFilterNetwork
            case .auth: .diagnosticsFilterAuth
            case .ledger: .diagnosticsFilterLedger
            case .checkin: .diagnosticsFilterCheckin
            case .storage: .diagnosticsFilterStorage
            }
        }

        func matches(_ entry: DiagnosticLogEntry) -> Bool {
            switch self {
            case .all: true
            case .errorsOnly: entry.level.isErrorOrNotice
            case .network: entry.category == "network"
            case .auth: entry.category == "auth"
            case .ledger: entry.category == "ledger"
            case .checkin: entry.category == "checkin" || entry.category == "intents"
            case .storage: entry.category == "storage"
            }
        }
    }

    let configVersion: String

    @State private var entries: [DiagnosticLogEntry] = []
    @State private var selectedFilter: FilterOption = .all
    @State private var isLoading = false
    @State private var toastMessage: String?

    init(configVersion: String = "") {
        self.configVersion = configVersion
    }

    private var filteredEntries: [DiagnosticLogEntry] {
        entries.filter { selectedFilter.matches($0) }
    }

    private var exportText: String {
        filteredEntries.map(\.formattedLine).joined(separator: "\n")
    }

    private var exportFile: DiagnosticLogFile {
        DiagnosticLogFile(filename: DiagnosticLogStore.makeExportFilename(), content: exportText)
    }

    var body: some View {
        VStack(spacing: 0) {
            filterStrip
                .padding(.horizontal, MiraSpacing.medium)
                .padding(.vertical, MiraSpacing.xSmall)
                .background(MiraSurface.canvas)

            Divider().overlay(MiraSurface.hairline)

            List {
                if isLoading {
                    HStack(spacing: MiraSpacing.small) {
                        ProgressView()
                        Text(.diagnosticsLoading)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, MiraSpacing.medium)
                } else if filteredEntries.isEmpty {
                    Text(
                        entries.isEmpty
                            ? String(localized: .diagnosticsEmptySession) : String(localized: .diagnosticsEmptyFiltered)
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, MiraSpacing.medium)
                } else {
                    Section {
                        ForEach(filteredEntries.reversed()) { entry in
                            logRow(entry)
                        }
                    } header: {
                        HStack {
                            Text(.diagnosticsEntryCount(filteredEntries.count))
                            Spacer()
                            if !configVersion.isEmpty {
                                Text(configVersion)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .font(.caption)
                        .miraMonospacedMetric()
                    }
                }
            }
            #if os(iOS)
                .listStyle(.insetGrouped)
            #endif
        }
        .background(MiraSurface.canvas)
        .miraToast(message: $toastMessage)
        .navigationTitle(.settingsDiagnostics)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await loadLogs() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(isLoading)

                #if canImport(UIKit)
                    Button {
                        UIPasteboard.general.string = exportText
                        toastMessage = String(localized: .diagnosticsCopiedToast)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(filteredEntries.isEmpty)
                #endif

                ShareLink(
                    item: exportFile,
                    preview: SharePreview(exportFile.filename, image: Image(systemName: "doc.text"))
                ) {
                    Image(systemName: "square.and.arrow.up")
                }
                .disabled(filteredEntries.isEmpty)
            }
        }
        .task {
            await loadLogs()
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MiraSpacing.xSmall) {
                ForEach(FilterOption.allCases) { option in
                    let isSelected = option == selectedFilter
                    Button {
                        selectedFilter = option
                    } label: {
                        Text(option.title)
                            .font(.caption.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? MiraSurface.card : MiraSurface.elevated)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        isSelected ? MiraSemanticColor.accent.opacity(0.6) : MiraSurface.hairline,
                                        lineWidth: isSelected ? 1.2 : 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func logRow(_ entry: DiagnosticLogEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(entry.timeText)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                StatusBadge(entry.category, tone: badgeTone(for: entry.level))
                if entry.level == .error || entry.level == .fault {
                    Text(entry.level.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MiraSemanticColor.error)
                } else if entry.level == .notice {
                    Text(entry.level.label)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(MiraSemanticColor.warning)
                }
                Spacer()
            }

            Text(entry.message)
                .font(.caption.monospaced())
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }

    private func badgeTone(for level: DiagnosticLogEntry.Level) -> StatusBadgeTone {
        switch level {
        case .error, .fault: .error
        case .notice: .warning
        case .debug, .info: .neutral
        }
    }

    private func loadLogs() async {
        isLoading = true
        defer { isLoading = false }
        entries = await DiagnosticLogStore.fetchCurrentProcessLogs()
    }
}
