import Foundation
import MiraDomain

/// 演示模式全栈内存容器：模拟短延迟与内存态更新，零网络/磁盘/Keychain 副作用。
public actor DemoEnvironment: SessionStoring, DeviceTemplateStoring, RoleCacheStoring, GachaProfileLinking,
    BindingServing
{
    var sessions: [UUID: AccountSession]
    var templates: [DeviceTemplate]
    var rolesByAccount: [UUID: [GameRole]]
    var checkinStatuses: [CheckinTarget: CheckinStatus]
    var checkinLogs: [CheckinLog]
    var cnMissionSummary: CNMissionSummary
    var gachaProfiles: [String: GachaProfile]
    var genshinRecords: [String: [GenshinGachaRecord]]
    var starRailRecords: [String: [StarRailGachaRecord]]
    var zzzRecords: [String: [ZZZGachaRecord]]
    var simulatedCaptchaPendingKeys: Set<CheckinTarget>

    public init() {
        let seed = DemoSeedData.makeInitialSnapshot()
        self.sessions = seed.sessions
        self.templates = seed.templates
        self.rolesByAccount = seed.rolesByAccount
        self.checkinStatuses = seed.checkinStatuses
        self.checkinLogs = seed.checkinLogs
        self.cnMissionSummary = seed.cnMissionSummary
        self.gachaProfiles = seed.gachaProfiles
        self.genshinRecords = seed.genshinRecords
        self.starRailRecords = seed.starRailRecords
        self.zzzRecords = seed.zzzRecords
        self.simulatedCaptchaPendingKeys = seed.simulatedCaptchaPendingKeys
    }

    // MARK: - SessionStoring & DeviceTemplateStoring

    public func allSessions() async throws -> [AccountSession] {
        sessions.values.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func session(id: UUID) async throws -> AccountSession? {
        sessions[id]
    }

    public func session(region: AccountRegion, aid: String) async throws -> AccountSession? {
        sessions.values.first { $0.region == region && $0.aid == aid }
    }

    public func upsert(_ session: AccountSession) async throws {
        sessions[session.id] = session
    }

    public func deleteSession(id: UUID) async throws {
        sessions.removeValue(forKey: id)
    }

    public func allTemplates() async throws -> [DeviceTemplate] {
        templates
    }

    public func template(id: UUID) async throws -> DeviceTemplate? {
        templates.first { $0.id == id }
    }

    public func upsert(_ template: DeviceTemplate) async throws {
        if let index = templates.firstIndex(where: { $0.id == template.id }) {
            templates[index] = template
        } else {
            templates.append(template)
        }
    }

    public func deleteTemplate(id: UUID) async throws {
        templates.removeAll { $0.id == id }
    }

    // MARK: - RoleCacheStoring & GachaProfileLinking & BindingServing

    public func roles(accountID: UUID) async throws -> [GameRole] {
        rolesByAccount[accountID] ?? []
    }

    public func allRoles() async throws -> [GameRole] {
        rolesByAccount.values.flatMap { $0 }
    }

    public func replaceRoles(accountID: UUID, roles: [GameRole]) async throws {
        rolesByAccount[accountID] = roles
    }

    public func deleteRoles(accountID: UUID) async throws {
        rolesByAccount.removeValue(forKey: accountID)
    }

    public func detachAccount(accountID: UUID) async throws {
        for (key, var profile) in gachaProfiles where profile.accountID == accountID {
            profile.accountID = nil
            gachaProfiles[key] = profile
        }
    }

    public func relinkAccount(accountID: UUID, roles: [GameRole]) async throws {
        for role in roles {
            let key = "\(role.game.rawValue):\(role.uid)"
            if var profile = gachaProfiles[key] {
                profile.accountID = accountID
                gachaProfiles[key] = profile
            }
        }
    }

    public func fetchRoles(accountID: UUID) async throws -> [GameRole] {
        try await Task.sleep(for: .milliseconds(250))
        return rolesByAccount[accountID] ?? []
    }

    public func fetchRoles(ephemeralSession: AccountSession) async throws -> [GameRole] {
        try await Task.sleep(for: .milliseconds(250))
        return rolesByAccount[ephemeralSession.id] ?? []
    }
}
