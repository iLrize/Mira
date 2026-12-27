import Foundation
import MiraDomain
import Synchronization

/// 三游戏抽卡在线同步服务，复用泛型分页拉取并保留各游戏独立分表写入。
public nonisolated final class GachaSyncService: Sendable {
    private let genshinStore: any GenshinGachaStoring
    private let starRailStore: any StarRailGachaStoring
    private let zzzStore: any ZZZGachaStoring
    private let authAPI: GachaAuthAPI?
    private let genshinAPI: GenshinGachaAPI?
    private let starRailAPI: StarRailGachaAPI?
    private let zzzAPI: ZZZGachaAPI?

    public init(
        genshinStore: any GenshinGachaStoring,
        starRailStore: any StarRailGachaStoring,
        zzzStore: any ZZZGachaStoring,
        authAPI: GachaAuthAPI? = nil,
        genshinAPI: GenshinGachaAPI? = nil,
        starRailAPI: StarRailGachaAPI? = nil,
        zzzAPI: ZZZGachaAPI? = nil
    ) {
        self.genshinStore = genshinStore
        self.starRailStore = starRailStore
        self.zzzStore = zzzStore
        self.authAPI = authAPI
        self.genshinAPI = genshinAPI
        self.starRailAPI = starRailAPI
        self.zzzAPI = zzzAPI
    }

    public var canDirectSync: Bool {
        authAPI != nil
    }

    public func fetchAuthKey(for role: GameRole) async throws -> GachaAuthKey {
        guard let authAPI else {
            throw MiraError.gachaAuthKeyInvalid
        }
        return try await authAPI.fetchAuthKey(accountID: role.accountID, role: role)
    }

    public func sync(
        authKey: GachaAuthKey,
        preferredRole: GameRole?,
        onProgress: @escaping @Sendable (GachaSyncProgress) async -> Void
    ) async throws {
        switch authKey.game {
        case .genshin:
            guard let genshinAPI else { return }
            let store = genshinStore
            try await syncPools(
                game: .genshin,
                pools: [GenshinPool.character, .weapon, .chronicled, .standard, .novice],
                poolCode: \.rawValue,
                authKey: authKey,
                preferredRole: preferredRole,
                existingProfiles: { try await store.profiles() },
                latestRecordID: { uid, pool in
                    try await store.latestRecordID(uid: uid, pool: pool)
                },
                fetchPage: { pool, endID in
                    try await genshinAPI.fetchPage(authKey: authKey, pool: pool, endID: endID)
                },
                recordID: \.recordID,
                recordUID: \.uid,
                upsertProfile: { profile in
                    try await store.upsertProfile(profile)
                },
                insertRecords: { records in
                    try await store.insertRecords(records)
                },
                onProgress: onProgress
            )

        case .starRail:
            guard let starRailAPI else { return }
            let store = starRailStore
            try await syncPools(
                game: .starRail,
                pools: [StarRailPool.character, .lightCone, .collabCharacter, .collabLightCone, .standard, .novice],
                poolCode: \.rawValue,
                authKey: authKey,
                preferredRole: preferredRole,
                existingProfiles: { try await store.profiles() },
                latestRecordID: { uid, pool in
                    try await store.latestRecordID(uid: uid, pool: pool)
                },
                fetchPage: { pool, endID in
                    try await starRailAPI.fetchPage(authKey: authKey, pool: pool, endID: endID)
                },
                recordID: \.recordID,
                recordUID: \.uid,
                upsertProfile: { profile in
                    try await store.upsertProfile(profile)
                },
                insertRecords: { records in
                    try await store.insertRecords(records)
                },
                onProgress: onProgress
            )

        case .zzz:
            guard let zzzAPI else { return }
            let store = zzzStore
            try await syncPools(
                game: .zzz,
                pools: [ZZZPool.exclusive, .wEngine, .bangboo, .standard],
                poolCode: \.rawValue,
                authKey: authKey,
                preferredRole: preferredRole,
                existingProfiles: { try await store.profiles() },
                latestRecordID: { uid, pool in
                    try await store.latestRecordID(uid: uid, pool: pool)
                },
                fetchPage: { pool, endID in
                    try await zzzAPI.fetchPage(authKey: authKey, pool: pool, endID: endID)
                },
                recordID: \.recordID,
                recordUID: \.uid,
                upsertProfile: { profile in
                    try await store.upsertProfile(profile)
                },
                insertRecords: { records in
                    try await store.insertRecords(records)
                },
                onProgress: onProgress
            )

        default:
            break
        }
    }

    private func syncPools<Pool: Sendable, Record: Sendable>(
        game: GameID,
        pools: [Pool],
        poolCode: (Pool) -> String,
        authKey: GachaAuthKey,
        preferredRole: GameRole?,
        existingProfiles: () async throws -> [GachaProfile],
        latestRecordID: (String, Pool) async throws -> String?,
        fetchPage: @escaping @Sendable (Pool, String) async throws -> [Record],
        recordID: @escaping @Sendable (Record) -> String,
        recordUID: @escaping @Sendable (Record) -> String,
        upsertProfile: @escaping @Sendable (GachaProfile) async throws -> Void,
        insertRecords: @escaping @Sendable ([Record]) async throws -> Int,
        onProgress: @escaping @Sendable (GachaSyncProgress) async -> Void
    ) async throws {
        let now = Date()
        let existingByUID = Dictionary(
            (try await existingProfiles()).map { ($0.uid, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var detectedUID = preferredRole?.uid
        let hasUpsertedProfile = Mutex<Bool>(false)

        @Sendable func buildProfile(uid: String) -> GachaProfile {
            let existing = existingByUID[uid]
            let resolvedNickname: String =
                if let roleNick = preferredRole?.nickname, !roleNick.isEmpty {
                    roleNick
                } else {
                    existing?.nickname ?? ""
                }
            return GachaProfile(
                game: game,
                uid: uid,
                accountID: preferredRole?.accountID ?? existing?.accountID,
                regionCode: authKey.regionCode.isEmpty ? (existing?.regionCode ?? "") : authKey.regionCode,
                regionTimeZone: existing?.regionTimeZone
                    ?? GachaProfile.defaultTimeZoneOffset(for: authKey.regionCode),
                nickname: resolvedNickname,
                lastSyncedAt: now
            )
        }

        for pool in pools {
            let latestID: String? =
                if let uid = detectedUID {
                    try await latestRecordID(uid, pool)
                } else {
                    nil
                }

            let persistedUID = Mutex<String?>(detectedUID)
            _ = try await GachaPaginationRunner.syncPool(
                poolCode: poolCode(pool),
                localLatestID: latestID,
                recordID: recordID,
                fetchPage: { endID in
                    let pageItems = try await fetchPage(pool, endID)
                    if let firstUID = pageItems.first.map(recordUID) {
                        persistedUID.withLock { current in
                            if current == nil { current = firstUID }
                        }
                    }
                    return pageItems
                },
                persistPage: { novel in
                    let uidToUpsert: String? = persistedUID.withLock { current in
                        let resolved = current ?? novel.first.map(recordUID)
                        current = resolved
                        guard let resolved else { return nil }
                        let shouldUpsert = hasUpsertedProfile.withLock { done -> Bool in
                            if done { return false }
                            done = true
                            return true
                        }
                        return shouldUpsert ? resolved : nil
                    }
                    if let uidToUpsert {
                        try await upsertProfile(buildProfile(uid: uidToUpsert))
                    }
                    return try await insertRecords(novel)
                },
                onProgress: onProgress
            )
            detectedUID = persistedUID.withLock { $0 }
        }

        // 即使本次增量同步 0 条新增记录，仍刷新档案的 lastSyncedAt（并保证直连首同步落盘档案行）。
        if let finalUID = detectedUID, !hasUpsertedProfile.withLock({ $0 }) {
            try await upsertProfile(buildProfile(uid: finalUID))
        }
    }
}
