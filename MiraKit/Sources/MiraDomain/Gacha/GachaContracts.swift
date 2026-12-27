import Foundation

/// 账号与抽卡档案关联协议：删号仅置空 `account_id`，保留全部抽卡历史。
public protocol GachaProfileLinking: Sendable {
    func detachAccount(accountID: UUID) async throws
    func relinkAccount(accountID: UUID, roles: [GameRole]) async throws
}
