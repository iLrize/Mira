import Foundation

public protocol RoleCacheStoring: Sendable {
    func roles(accountID: UUID) async throws -> [GameRole]
    func allRoles() async throws -> [GameRole]
    func replaceRoles(accountID: UUID, roles: [GameRole]) async throws
    func deleteRoles(accountID: UUID) async throws
}

/// 绑定角色查询服务；`ephemeralSession` 重载用于登录落盘前预拉取。
public protocol BindingServing: Sendable {
    func fetchRoles(accountID: UUID) async throws -> [GameRole]
    func fetchRoles(ephemeralSession: AccountSession) async throws -> [GameRole]
}
