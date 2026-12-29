import AppIntents
import Foundation
import MiraDomain
import MiraUI
import WidgetKit

struct WidgetRoleEntity: AppEntity {
    let id: String
    let gameRawValue: String
    let uid: String
    let displayTitle: String
    let subtitle: String

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "widget.entity.role.type")
    static let defaultQuery = WidgetRoleQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: LocalizedStringResource(stringLiteral: displayTitle),
            subtitle: LocalizedStringResource(stringLiteral: subtitle)
        )
    }

    var game: GameID? {
        GameID(rawValue: gameRawValue)
    }

    init(role: GameRole) {
        self.id = GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)
        self.gameRawValue = role.game.rawValue
        self.uid = role.uid
        let gameTitle = DomainDisplayFormatter.compactGameName(role.game)
        let roleLabel = DomainDisplayFormatter.roleIdentitySubtitle(for: role, session: nil, sameGameCount: 1)
        self.displayTitle = "\(gameTitle) · \(roleLabel)"
        self.subtitle =
            "\(role.regionName.isEmpty ? DomainDisplayFormatter.regionName(role.accountRegion) : role.regionName) · \(role.uid)"
    }
}

struct WidgetRoleQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetRoleEntity] {
        let all = await loadEntities()
        let wanted = Set(identifiers)
        return all.filter { wanted.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WidgetRoleEntity] {
        await loadEntities()
    }

    /// 返回 `nil` 保持参数可选：未指定角色时默认展示首个可见便笺角色。
    func defaultResult() async -> WidgetRoleEntity? {
        nil
    }

    private func loadEntities() async -> [WidgetRoleEntity] {
        let roles = await WidgetRuntime.loadNoteEligibleRoles()
        return roles.map(WidgetRoleEntity.init(role:))
    }
}

struct SingleGameWidgetConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "widget.config.title"
    static let description = IntentDescription("widget.config.description")

    @Parameter(title: "widget.config.role")
    var role: WidgetRoleEntity?
}

struct RefreshNotesWidgetIntent: AppIntent {
    static let title: LocalizedStringResource = "widget.intent.refresh.title"
    static let description = IntentDescription("widget.intent.refresh.description")

    func perform() async throws -> some IntentResult {
        _ = await WidgetRuntime.fetchMultiSnapshots(limit: 6, triggerSilentCheckin: true)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
