import CoreTransferable
import Foundation
import MiraDomain
import OSLog
import UniformTypeIdentifiers

nonisolated struct DiagnosticLogEntry: Identifiable, Sendable, Hashable {
    enum Level: String, Sendable, Hashable {
        case debug
        case info
        case notice
        case error
        case fault

        var label: String {
            switch self {
            case .debug: "DEBUG"
            case .info: "INFO"
            case .notice: "NOTICE"
            case .error: "ERROR"
            case .fault: "FAULT"
            }
        }

        var isErrorOrNotice: Bool {
            self == .error || self == .fault || self == .notice
        }
    }

    let id: Int
    let date: Date
    let category: String
    let level: Level
    let message: String

    var formattedLine: String {
        "[\(date.formatted(.iso8601))] [\(level.label)] [\(category)] \(message)"
    }

    var timeText: String {
        date.formatted(date: .omitted, time: .standard)
    }
}

/// `.log` 导出载体；显式 `nonisolated` 避免分享面板在后台 XPC 线程命中 `MainActor` 断言。
nonisolated struct DiagnosticLogFile: Transferable, Sendable {
    let filename: String
    let content: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { file in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(file.filename)
            try Data(file.content.utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

nonisolated enum DiagnosticLogStore {
    static func makeExportFilename(now: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let stamp = String(
            format: "%04d%02d%02d-%02d%02d%02d",
            c.year ?? 1970,
            c.month ?? 1,
            c.day ?? 1,
            c.hour ?? 0,
            c.minute ?? 0,
            c.second ?? 0
        )
        return "mira-diagnostics-\(stamp).log"
    }

    @concurrent
    static func fetchCurrentProcessLogs(lookbackSeconds: TimeInterval = 3_600) async -> [DiagnosticLogEntry] {
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let since = store.position(date: Date().addingTimeInterval(-lookbackSeconds))
            let predicate = NSPredicate(format: "subsystem == %@", MiraLog.subsystem)
            let rawEntries = try store.getEntries(at: since, matching: predicate)
            var result: [DiagnosticLogEntry] = []
            var nextID = 0
            for raw in rawEntries {
                guard let log = raw as? OSLogEntryLog else { continue }
                result.append(
                    DiagnosticLogEntry(
                        id: nextID,
                        date: log.date,
                        category: log.category,
                        level: mapLevel(log.level),
                        message: log.composedMessage
                    )
                )
                nextID += 1
            }
            return result
        } catch {
            return [
                DiagnosticLogEntry(
                    id: 0,
                    date: Date(),
                    category: "diagnostics",
                    level: .error,
                    message: "Failed to query OSLogStore: \(error.localizedDescription)"
                )
            ]
        }
    }

    private static func mapLevel(_ level: OSLogEntryLog.Level) -> DiagnosticLogEntry.Level {
        switch level {
        case .debug: .debug
        case .info: .info
        case .notice: .notice
        case .error: .error
        case .fault: .fault
        default: .info
        }
    }
}
