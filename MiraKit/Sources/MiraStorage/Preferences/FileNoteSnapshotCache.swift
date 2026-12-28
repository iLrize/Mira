import Foundation
import MiraDomain
import Synchronization

/// App Group 原子 JSON 文件便笺缓存；`Mutex` 串行化进程内读-改-写以防并发丢写。
public final class FileNoteSnapshotCache: NoteSnapshotCaching, Sendable {
    public static let shared = FileNoteSnapshotCache()

    private static let fileName = "mira_notes_cache_v1.json"
    private static let fallbackDefaultsKey = "mira.notesCacheFallbackV1"

    private let appGroupID: String
    private let customFileURL: URL?
    private let ioLock = Mutex<Void>(())

    public init(appGroupID: String = MiraAppIdentifiers.appGroupID, customFileURL: URL? = nil) {
        self.appGroupID = appGroupID
        self.customFileURL = customFileURL
    }

    public func loadAll() -> [String: GameNoteSnapshot] {
        ioLock.withLock { _ in loadAllLocked() }
    }

    public func snapshot(game: GameID, uid: String) -> GameNoteSnapshot? {
        ioLock.withLock { _ in loadAllLocked()[GameNoteSnapshot.cacheKey(game: game, uid: uid)] }
    }

    public func save(_ snapshot: GameNoteSnapshot) {
        ioLock.withLock { _ in
            var current = loadAllLocked()
            current[snapshot.id] = snapshot
            persistLocked(current)
        }
    }

    public func saveBatch(_ snapshots: [GameNoteSnapshot]) {
        guard !snapshots.isEmpty else { return }
        ioLock.withLock { _ in
            var current = loadAllLocked()
            for item in snapshots {
                current[item.id] = item
            }
            persistLocked(current)
        }
    }

    public func removeSnapshots(forAccountID accountID: UUID) {
        ioLock.withLock { _ in
            var current = loadAllLocked()
            let before = current.count
            current = current.filter { $0.value.accountID != accountID }
            if current.count != before {
                persistLocked(current)
            }
        }
    }

    private func loadAllLocked() -> [String: GameNoteSnapshot] {
        if let url = cacheFileURL(), let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode([String: GameNoteSnapshot].self, from: data)
        {
            return decoded
        }
        if let data = fallbackDefaults().data(forKey: Self.fallbackDefaultsKey),
            let decoded = try? JSONDecoder().decode([String: GameNoteSnapshot].self, from: data)
        {
            return decoded
        }
        return [:]
    }

    private func persistLocked(_ map: [String: GameNoteSnapshot]) {
        do {
            let data = try JSONEncoder().encode(map)
            if let url = cacheFileURL() {
                let dir = url.deletingLastPathComponent()
                if !FileManager.default.fileExists(atPath: dir.path) {
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                }
                try data.write(to: url, options: .atomic)
            } else {
                fallbackDefaults().set(data, forKey: Self.fallbackDefaultsKey)
            }
        } catch {
            MiraLog.storage.notice(
                "Failed to persist note snapshot cache: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func cacheFileURL() -> URL? {
        if let customFileURL {
            return customFileURL
        }
        return FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(Self.fileName)
    }

    private func fallbackDefaults() -> UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }
}
