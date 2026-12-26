import Foundation

/// 通行证会话存储契约（生产实现带内存缓存，减少 Keychain I/O）。
public protocol SessionStoring: Sendable {
    func allSessions() async throws -> [AccountSession]
    func session(id: UUID) async throws -> AccountSession?
    func session(region: AccountRegion, aid: String) async throws -> AccountSession?
    func upsert(_ session: AccountSession) async throws
    func deleteSession(id: UUID) async throws
}

public protocol DeviceTemplateStoring: Sendable {
    func allTemplates() async throws -> [DeviceTemplate]
    func template(id: UUID) async throws -> DeviceTemplate?
    func upsert(_ template: DeviceTemplate) async throws
    func deleteTemplate(id: UUID) async throws
}
