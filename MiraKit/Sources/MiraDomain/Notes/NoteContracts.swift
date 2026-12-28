import Foundation

public protocol NotesServing: Sendable {
    func fetchNote(for role: GameRole, session: AccountSession) async throws -> GameNoteSnapshot
}

public protocol NoteSnapshotCaching: Sendable {
    func loadAll() -> [String: GameNoteSnapshot]
    func snapshot(game: GameID, uid: String) -> GameNoteSnapshot?
    func save(_ snapshot: GameNoteSnapshot)
    func saveBatch(_ snapshots: [GameNoteSnapshot])
    func removeSnapshots(forAccountID accountID: UUID)
}
