import Foundation
import MiraDomain
import Synchronization

public final class InMemoryNoteSnapshotCache: NoteSnapshotCaching, Sendable {
    private let storage = Mutex<[String: GameNoteSnapshot]>([:])

    public init(initial: [String: GameNoteSnapshot] = [:]) {
        self.storage.withLock { $0 = initial }
    }

    public func loadAll() -> [String: GameNoteSnapshot] {
        storage.withLock { $0 }
    }

    public func snapshot(game: GameID, uid: String) -> GameNoteSnapshot? {
        storage.withLock { $0[GameNoteSnapshot.cacheKey(game: game, uid: uid)] }
    }

    public func save(_ snapshot: GameNoteSnapshot) {
        storage.withLock { $0[snapshot.id] = snapshot }
    }

    public func saveBatch(_ snapshots: [GameNoteSnapshot]) {
        storage.withLock { map in
            for item in snapshots {
                map[item.id] = item
            }
        }
    }

    public func removeSnapshots(forAccountID accountID: UUID) {
        storage.withLock { map in
            map = map.filter { $0.value.accountID != accountID }
        }
    }
}

public final class InMemoryPreferencesStore: AppPreferencesStoring, Sendable {
    private struct State: Sendable {
        var checkinNotificationMode: CheckinNotificationMode = .all
        var noteDisplayPolicy = NoteDisplayPolicy()
        var staminaAlertEnabled = false
        var staminaAlertLeadOption: StaminaNotificationLeadOption = .oneHourBefore
    }

    private let state = Mutex(State())

    public init() {}

    public func checkinNotificationMode() -> CheckinNotificationMode {
        state.withLock { $0.checkinNotificationMode }
    }

    public func setCheckinNotificationMode(_ mode: CheckinNotificationMode) {
        state.withLock { $0.checkinNotificationMode = mode }
    }

    public func noteDisplayPolicy() -> NoteDisplayPolicy {
        state.withLock { $0.noteDisplayPolicy }
    }

    public func saveNoteDisplayPolicy(_ policy: NoteDisplayPolicy) {
        state.withLock { $0.noteDisplayPolicy = policy }
    }

    public func resetNoteDisplayPolicy() {
        state.withLock { $0.noteDisplayPolicy = NoteDisplayPolicy() }
    }

    public func isStaminaAlertEnabled() -> Bool {
        state.withLock { $0.staminaAlertEnabled }
    }

    public func setStaminaAlertEnabled(_ enabled: Bool) {
        state.withLock { $0.staminaAlertEnabled = enabled }
    }

    public func staminaAlertLeadOption() -> StaminaNotificationLeadOption {
        state.withLock { $0.staminaAlertLeadOption }
    }

    public func setStaminaAlertLeadOption(_ option: StaminaNotificationLeadOption) {
        state.withLock { $0.staminaAlertLeadOption = option }
    }
}
