import MiraDomain
import MiraUI
import SwiftUI
import UniformTypeIdentifiers

public struct GachaSyncSheet: View {
    let game: GameID
    let session: AccountSession?
    let onDirectSync: () -> Void
    let onURLSync: (String) -> Void
    let onImportFile: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pastedURL = ""

    public init(
        game: GameID,
        session: AccountSession?,
        onDirectSync: @escaping () -> Void,
        onURLSync: @escaping (String) -> Void,
        onImportFile: @escaping () -> Void
    ) {
        self.game = game
        self.session = session
        self.onDirectSync = onDirectSync
        self.onURLSync = onURLSync
        self.onImportFile = onImportFile
    }

    public var body: some View {
        let availability = GachaSyncAvailabilityEvaluator.evaluate(game: game, session: session)

        NavigationStack {
            Form {
                switch availability {
                case .available:
                    Section(.syncDirectHeader) {
                        Button(.syncDirectButton(DomainDisplayFormatter.gameName(game))) {
                            onDirectSync()
                        }
                    }
                case .degraded(let reason, _), .unavailable(let reason, _):
                    Section {
                        Text(reason.localizedMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section(.syncUrlHeader) {
                    TextField(.syncUrlPlaceholder, text: $pastedURL, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.footnote.monospaced())
                    Button(.syncUrlSubmit) {
                        onURLSync(pastedURL)
                    }
                    .disabled(pastedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section(.syncArchiveHeader) {
                    Button(.syncArchiveImportButton) {
                        onImportFile()
                    }
                }
            }
            .navigationTitle(.gachaActionSync)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(.commonCancel) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

public nonisolated struct UIGFExportDocument: FileDocument {
    public static let readableContentTypes: [UTType] = [.json]
    public let data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
