import Foundation

/// 实时便笺角色显隐与自定义排序规则。
public struct NoteDisplayPolicy: Sendable, Equatable, Hashable, Codable {
    public var orderedRoleKeys: [String]
    public var hiddenRoleKeys: Set<String>

    public init(orderedRoleKeys: [String] = [], hiddenRoleKeys: Set<String> = []) {
        self.orderedRoleKeys = orderedRoleKeys
        self.hiddenRoleKeys = hiddenRoleKeys
    }

    /// 默认排序：按账号列表顺序 + 游戏公测顺序 + UID，并仅保留支持实时便笺的游戏。
    public static func defaultSortedRoles(
        _ roles: [GameRole],
        sessions: [AccountSession]
    ) -> [GameRole] {
        let sessionOrder = Dictionary(uniqueKeysWithValues: sessions.enumerated().map { ($1.id, $0) })
        let gameOrder = Dictionary(uniqueKeysWithValues: GameID.allCases.enumerated().map { ($1, $0) })
        return
            roles
            .filter { GameManifest.supportsNotes(game: $0.game, in: $0.accountRegion) }
            .sorted { lhs, rhs in
                let lAcc = sessionOrder[lhs.accountID] ?? Int.max
                let rAcc = sessionOrder[rhs.accountID] ?? Int.max
                if lAcc != rAcc { return lAcc < rAcc }
                let lGame = gameOrder[lhs.game] ?? Int.max
                let rGame = gameOrder[rhs.game] ?? Int.max
                if lGame != rGame { return lGame < rGame }
                return lhs.uid < rhs.uid
            }
    }

    /// 应用自定义顺序与显隐策略：已排序角色优先按自定义次序排列，新绑定角色按默认次序追加在末尾。
    public func apply(
        to roles: [GameRole],
        sessions: [AccountSession],
        includeHidden: Bool = false
    ) -> [GameRole] {
        let baseline = Self.defaultSortedRoles(roles, sessions: sessions)
        let orderIndex = Dictionary(
            orderedRoleKeys.enumerated().map { ($1, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let baselineIndex = Dictionary(
            baseline.enumerated().map { (GameNoteSnapshot.cacheKey(game: $1.game, uid: $1.uid), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        let sorted = baseline.sorted { lhs, rhs in
            let lKey = GameNoteSnapshot.cacheKey(game: lhs.game, uid: lhs.uid)
            let rKey = GameNoteSnapshot.cacheKey(game: rhs.game, uid: rhs.uid)
            let lRank = orderIndex[lKey]
            let rRank = orderIndex[rKey]
            switch (lRank, rRank) {
            case (let l?, let r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return (baselineIndex[lKey] ?? Int.max) < (baselineIndex[rKey] ?? Int.max)
            }
        }

        if includeHidden {
            return sorted
        }
        return sorted.filter { !hiddenRoleKeys.contains(GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid)) }
    }
}

public enum StaminaNotificationLeadOption: Int, Sendable, Codable, CaseIterable, Identifiable, Hashable {
    case atFull = 0
    case oneHourBefore = 60
    case twoHoursBefore = 120

    public var id: Int { rawValue }
}

public enum StaminaNotificationConstants {
    public static let identifierPrefix = "mira.notes.stamina."
    public static let categoryID = "mira.notes.stamina"
    public static let targetGameKey = "mira_notes_target_game"
    public static let targetUIDKey = "mira_notes_target_uid"

    public static func identifier(for game: GameID, uid: String) -> String {
        "\(identifierPrefix)\(game.rawValue).\(uid)"
    }
}
