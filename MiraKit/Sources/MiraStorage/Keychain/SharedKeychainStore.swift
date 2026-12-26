import Foundation
import MiraDomain
import Security
import Synchronization

/// Keychain 同步策略（仅本机或 iCloud Keychain 跨设备同步）。
public enum KeychainSyncPolicy: Sendable, Equatable {
    case localOnly
    case iCloudKeychain
}

/// Keychain 底层读写抽象，测试可注入内存实现规避 `-34018`。
public protocol KeychainBackend: Sendable {
    func load(accountKey: String, syncPolicy: KeychainSyncPolicy) throws -> Data?
    func loadAll(accountPrefix: String, syncPolicy: KeychainSyncPolicy) throws -> [String: Data]
    func save(data: Data, accountKey: String, syncPolicy: KeychainSyncPolicy) throws
    func delete(accountKey: String, syncPolicy: KeychainSyncPolicy) throws
}

/// 基于 `Security.framework` 的共享 Keychain 后端（支持同 Team ID 下多目标互通凭证）。
public struct SecKeychainBackend: KeychainBackend {
    public static let defaultService = MiraAppIdentifiers.keychainService

    public let service: String
    public let accessGroup: String?

    public init(service: String = Self.defaultService, accessGroup: String?) {
        self.service = service
        self.accessGroup = accessGroup
    }

    /// 从宿主 `Info.plist` 读取由 Xcode 构建期展开的 `MiraAppIdentifierPrefix`，
    /// 避免在源码中硬编码 Apple Developer Team ID。
    public static func resolveAccessGroup(bundle: Bundle = .main) -> String? {
        guard let prefix = bundle.object(forInfoDictionaryKey: "MiraAppIdentifierPrefix") as? String,
            !prefix.isEmpty,
            !prefix.contains("$(")
        else {
            return nil
        }
        return "\(prefix)\(MiraAppIdentifiers.keychainService)"
    }

    public func load(accountKey: String, syncPolicy: KeychainSyncPolicy) throws -> Data? {
        var query = baseQuery(accountKey: accountKey, syncPolicy: syncPolicy)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw MiraError.keychainFailure(status: status)
        }
        return item as? Data
    }

    public func loadAll(accountPrefix: String, syncPolicy: KeychainSyncPolicy) throws -> [String: Data] {
        var query = baseQuery(accountKey: nil, syncPolicy: syncPolicy)
        query[kSecReturnAttributes as String] = kCFBooleanTrue
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitAll

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return [:]
        }
        guard status == errSecSuccess else {
            throw MiraError.keychainFailure(status: status)
        }
        guard let rows = result as? [[String: Any]] else {
            return [:]
        }

        var output: [String: Data] = [:]
        for row in rows {
            guard let account = row[kSecAttrAccount as String] as? String,
                account.hasPrefix(accountPrefix),
                let data = row[kSecValueData as String] as? Data
            else {
                continue
            }
            output[account] = data
        }
        return output
    }

    public func save(data: Data, accountKey: String, syncPolicy: KeychainSyncPolicy) throws {
        let query = baseQuery(accountKey: accountKey, syncPolicy: syncPolicy)
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw MiraError.keychainFailure(status: updateStatus)
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        // 锁屏状态下快捷指令后台签到与小组件仍需读取凭证，因此选用 AfterFirstUnlock。
        addQuery[kSecAttrAccessible as String] =
            syncPolicy == .iCloudKeychain
            ? kSecAttrAccessibleAfterFirstUnlock
            : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw MiraError.keychainFailure(status: addStatus)
        }
    }

    public func delete(accountKey: String, syncPolicy: KeychainSyncPolicy) throws {
        let query = baseQuery(accountKey: accountKey, syncPolicy: syncPolicy)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw MiraError.keychainFailure(status: status)
        }
    }

    private func baseQuery(accountKey: String?, syncPolicy: KeychainSyncPolicy) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: syncPolicy == .iCloudKeychain
                ? kCFBooleanTrue as Any
                : kCFBooleanFalse as Any,
        ]
        if let accountKey {
            query[kSecAttrAccount as String] = accountKey
        }
        if let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }
}

public final class InMemoryKeychainBackend: KeychainBackend, Sendable {
    private struct Storage: Sendable {
        var local: [String: Data] = [:]
        var synced: [String: Data] = [:]
    }

    private let state = Mutex(Storage())

    public init() {}

    public func load(accountKey: String, syncPolicy: KeychainSyncPolicy) throws -> Data? {
        state.withLock { storage in
            switch syncPolicy {
            case .localOnly: storage.local[accountKey]
            case .iCloudKeychain: storage.synced[accountKey]
            }
        }
    }

    public func loadAll(accountPrefix: String, syncPolicy: KeychainSyncPolicy) throws -> [String: Data] {
        state.withLock { storage in
            let source = syncPolicy == .localOnly ? storage.local : storage.synced
            return source.filter { $0.key.hasPrefix(accountPrefix) }
        }
    }

    public func save(data: Data, accountKey: String, syncPolicy: KeychainSyncPolicy) throws {
        state.withLock { storage in
            switch syncPolicy {
            case .localOnly: storage.local[accountKey] = data
            case .iCloudKeychain: storage.synced[accountKey] = data
            }
        }
    }

    public func delete(accountKey: String, syncPolicy: KeychainSyncPolicy) throws {
        state.withLock { storage in
            switch syncPolicy {
            case .localOnly:
                _ = storage.local.removeValue(forKey: accountKey)
            case .iCloudKeychain:
                _ = storage.synced.removeValue(forKey: accountKey)
            }
        }
    }
}

private struct KeychainEnvelope<Value: Codable & Sendable>: Codable, Sendable {
    let schemaVersion: Int
    let payload: Value
}

/// 共享 Keychain 仓库：按 `mira.session.v1.<UUID>` 分键持久化，避免跨进程并发写覆盖。
public actor SharedKeychainStore: SessionStoring, DeviceTemplateStoring {
    public static let sessionKeyPrefix = "mira.session.v1."
    public static let templatesKey = "mira.device_templates.v1"

    private let backend: any KeychainBackend
    private var syncPolicy: KeychainSyncPolicy
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    /// 进程内缓存，降低 `RequestPipeline` 每次按 `accountID` 取会话的 Keychain I/O 开销。
    private var sessionCache: [UUID: AccountSession]?
    private var templateCache: [DeviceTemplate]?

    public init(
        backend: any KeychainBackend,
        syncPolicy: KeychainSyncPolicy = .localOnly
    ) {
        self.backend = backend
        self.syncPolicy = syncPolicy
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    // MARK: - SessionStoring

    public func allSessions() async throws -> [AccountSession] {
        let map = try loadSessionsIfNeeded()
        return map.values.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    public func session(id: UUID) async throws -> AccountSession? {
        let map = try loadSessionsIfNeeded()
        return map[id]
    }

    public func session(region: AccountRegion, aid: String) async throws -> AccountSession? {
        let map = try loadSessionsIfNeeded()
        return map.values.first { $0.region == region && $0.aid == aid }
    }

    public func upsert(_ session: AccountSession) async throws {
        var map = try loadSessionsIfNeeded()
        let key = Self.sessionKey(for: session.id)
        let data = try encoder.encode(KeychainEnvelope(schemaVersion: 1, payload: session))
        try backend.save(data: data, accountKey: key, syncPolicy: syncPolicy)
        map[session.id] = session
        sessionCache = map
    }

    public func deleteSession(id: UUID) async throws {
        var map = try loadSessionsIfNeeded()
        try backend.delete(accountKey: Self.sessionKey(for: id), syncPolicy: syncPolicy)
        map.removeValue(forKey: id)
        sessionCache = map
    }

    // MARK: - DeviceTemplateStoring

    public func allTemplates() async throws -> [DeviceTemplate] {
        try loadTemplatesIfNeeded()
    }

    public func template(id: UUID) async throws -> DeviceTemplate? {
        try loadTemplatesIfNeeded().first { $0.id == id }
    }

    public func upsert(_ template: DeviceTemplate) async throws {
        var list = try loadTemplatesIfNeeded()
        if let index = list.firstIndex(where: { $0.id == template.id }) {
            list[index] = template
        } else {
            list.append(template)
        }
        let data = try encoder.encode(KeychainEnvelope(schemaVersion: 1, payload: list))
        try backend.save(data: data, accountKey: Self.templatesKey, syncPolicy: syncPolicy)
        templateCache = list
    }

    public func deleteTemplate(id: UUID) async throws {
        var list = try loadTemplatesIfNeeded()
        list.removeAll { $0.id == id }
        let data = try encoder.encode(KeychainEnvelope(schemaVersion: 1, payload: list))
        try backend.save(data: data, accountKey: Self.templatesKey, syncPolicy: syncPolicy)
        templateCache = list
    }

    // MARK: - 缓存失效与同步域迁移

    /// 清空进程内缓存，以读取跨进程最新换票结果。
    public func invalidateCache() {
        sessionCache = nil
        templateCache = nil
    }

    /// 切换同步策略时迁移全部既有凭证至目标同步域并清理旧域副本。
    public func migrateSyncPolicy(to newPolicy: KeychainSyncPolicy) async throws {
        guard newPolicy != syncPolicy else {
            return
        }
        let oldPolicy = syncPolicy
        let existingSessions = try loadSessionsIfNeeded()
        let existingTemplates = try loadTemplatesIfNeeded()

        for session in existingSessions.values {
            let key = Self.sessionKey(for: session.id)
            let data = try encoder.encode(KeychainEnvelope(schemaVersion: 1, payload: session))
            try backend.save(data: data, accountKey: key, syncPolicy: newPolicy)
            try backend.delete(accountKey: key, syncPolicy: oldPolicy)
        }

        if !existingTemplates.isEmpty {
            let data = try encoder.encode(KeychainEnvelope(schemaVersion: 1, payload: existingTemplates))
            try backend.save(data: data, accountKey: Self.templatesKey, syncPolicy: newPolicy)
            try backend.delete(accountKey: Self.templatesKey, syncPolicy: oldPolicy)
        }

        syncPolicy = newPolicy
        MiraLog.storage.info("Migrated Keychain sync policy successfully")
    }

    // MARK: - 内部加载辅助

    private static func sessionKey(for id: UUID) -> String {
        "\(sessionKeyPrefix)\(id.uuidString)"
    }

    private func loadSessionsIfNeeded() throws -> [UUID: AccountSession] {
        if let sessionCache {
            return sessionCache
        }
        let rawMap = try backend.loadAll(accountPrefix: Self.sessionKeyPrefix, syncPolicy: syncPolicy)
        var result: [UUID: AccountSession] = [:]
        for (key, data) in rawMap {
            do {
                let envelope = try decoder.decode(KeychainEnvelope<AccountSession>.self, from: data)
                result[envelope.payload.id] = envelope.payload
            } catch {
                MiraLog.storage.error(
                    "Failed to decode Keychain session item key=\(key, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        sessionCache = result
        return result
    }

    private func loadTemplatesIfNeeded() throws -> [DeviceTemplate] {
        if let templateCache {
            return templateCache
        }
        guard let data = try backend.load(accountKey: Self.templatesKey, syncPolicy: syncPolicy) else {
            templateCache = []
            return []
        }
        let envelope = try decoder.decode(KeychainEnvelope<[DeviceTemplate]>.self, from: data)
        templateCache = envelope.payload
        return envelope.payload
    }
}
