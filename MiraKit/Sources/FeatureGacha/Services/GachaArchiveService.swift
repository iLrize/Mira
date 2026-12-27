import Foundation
import MiraDomain

public nonisolated struct GachaGameAnalysisSnapshot<Pool: Hashable & Sendable, Summary: Sendable>: Sendable {
    public let summariesByPool: [Pool: Summary]
    public let poolStripItems: [GachaPoolStripItem]
    public let hubDigest: GachaHubDigest
}

/// 抽卡档案聚合、全卡池保底分析与 UIGF v4.1 导入导出服务。
public nonisolated struct GachaArchiveService: Sendable {
    private let genshinStore: any GenshinGachaStoring
    private let starRailStore: any StarRailGachaStoring
    private let zzzStore: any ZZZGachaStoring

    public init(
        genshinStore: any GenshinGachaStoring,
        starRailStore: any StarRailGachaStoring,
        zzzStore: any ZZZGachaStoring
    ) {
        self.genshinStore = genshinStore
        self.starRailStore = starRailStore
        self.zzzStore = zzzStore
    }

    public func analyzeGenshin(
        profile: GachaProfile,
        catalog: StandardPoolCatalog
    ) async throws -> GachaGameAnalysisSnapshot<GenshinPool, GenshinPoolSummary> {
        let allRecords = try await genshinStore.fetchAllRecords(uid: profile.uid)
        let grouped = Dictionary(grouping: allRecords, by: \.pool)
        let orderedPools: [(pool: GenshinPool, title: String, primary: Bool, hideWhenEmpty: Bool)] = [
            (.character, String(localized: .poolGenshinCharacter), true, false),
            (.weapon, String(localized: .poolGenshinWeapon), true, false),
            (.standard, String(localized: .poolGenshinStandard), true, false),
            (.chronicled, String(localized: .poolGenshinChronicled), false, false),
            (.novice, String(localized: .poolGenshinNovice), false, true),
        ]
        var summaries: [GenshinPool: GenshinPoolSummary] = [:]
        var chips: [GachaPoolStripItem] = []
        for spec in orderedPools {
            let s = await GenshinPityAnalyzer.analyze(
                pool: spec.pool,
                orderedRecords: grouped[spec.pool] ?? [],
                catalog: catalog
            )
            summaries[spec.pool] = s
            if !spec.hideWhenEmpty || s.totalPulls > 0 {
                chips.append(
                    GachaPoolStripItem(
                        id: spec.pool.rawValue,
                        title: spec.title,
                        currentPity: s.currentPity,
                        hardPity: s.hardPity,
                        softPityStart: s.softPityStart,
                        totalPulls: s.totalPulls,
                        isGuaranteed: s.nextIsGuaranteed,
                        isPrimary: spec.primary
                    )
                )
            }
        }
        let sortedChips = Self.sortPoolChips(chips)
        let latest = summaries.values.flatMap(\.fiveStarEntries).max { lhs, rhs in
            if lhs.record.time != rhs.record.time {
                return lhs.record.time < rhs.record.time
            }
            return GachaPaginationRunner.compareNumericRecordID(lhs.record.recordID, rhs.record.recordID)
                == .orderedAscending
        }
        let totalTop = summaries.values.reduce(0) { $0 + $1.fiveStarEntries.count }
        let digest = Self.makeHubDigest(
            sortedChips: sortedChips,
            totalPulls: allRecords.count,
            topCount: totalTop,
            topLabel: "5★",
            latestName: latest?.record.name,
            latestCost: latest?.pullCost,
            latestTime: latest?.record.time,
            lastSyncedAt: profile.lastSyncedAt
        )
        return GachaGameAnalysisSnapshot(summariesByPool: summaries, poolStripItems: sortedChips, hubDigest: digest)
    }

    public func analyzeStarRail(
        profile: GachaProfile,
        catalog: StandardPoolCatalog
    ) async throws -> GachaGameAnalysisSnapshot<StarRailPool, StarRailPoolSummary> {
        let allRecords = try await starRailStore.fetchAllRecords(uid: profile.uid)
        let grouped = Dictionary(grouping: allRecords, by: \.pool)
        let orderedPools: [(pool: StarRailPool, title: String, primary: Bool, hideWhenEmpty: Bool)] = [
            (.character, String(localized: .poolStarrailCharacter), true, false),
            (.lightCone, String(localized: .poolStarrailLightcone), true, false),
            (.standard, String(localized: .poolStarrailStandard), true, false),
            (.collabCharacter, String(localized: .poolStarrailCollabCharacter), false, false),
            (.collabLightCone, String(localized: .poolStarrailCollabLightcone), false, false),
            (.novice, String(localized: .poolStarrailDeparture), false, true),
        ]
        var summaries: [StarRailPool: StarRailPoolSummary] = [:]
        var chips: [GachaPoolStripItem] = []
        for spec in orderedPools {
            let s = await StarRailPityAnalyzer.analyze(
                pool: spec.pool,
                orderedRecords: grouped[spec.pool] ?? [],
                catalog: catalog
            )
            summaries[spec.pool] = s
            if !spec.hideWhenEmpty || s.totalPulls > 0 {
                chips.append(
                    GachaPoolStripItem(
                        id: spec.pool.rawValue,
                        title: spec.title,
                        currentPity: s.currentPity,
                        hardPity: s.hardPity,
                        softPityStart: s.softPityStart,
                        totalPulls: s.totalPulls,
                        isGuaranteed: s.nextIsGuaranteed,
                        isPrimary: spec.primary
                    )
                )
            }
        }
        let sortedChips = Self.sortPoolChips(chips)
        let latest = summaries.values.flatMap(\.fiveStarEntries).max { lhs, rhs in
            if lhs.record.time != rhs.record.time {
                return lhs.record.time < rhs.record.time
            }
            return GachaPaginationRunner.compareNumericRecordID(lhs.record.recordID, rhs.record.recordID)
                == .orderedAscending
        }
        let totalTop = summaries.values.reduce(0) { $0 + $1.fiveStarEntries.count }
        let digest = Self.makeHubDigest(
            sortedChips: sortedChips,
            totalPulls: allRecords.count,
            topCount: totalTop,
            topLabel: "5★",
            latestName: latest?.record.name,
            latestCost: latest?.pullCost,
            latestTime: latest?.record.time,
            lastSyncedAt: profile.lastSyncedAt
        )
        return GachaGameAnalysisSnapshot(summariesByPool: summaries, poolStripItems: sortedChips, hubDigest: digest)
    }

    public func analyzeZZZ(
        profile: GachaProfile,
        catalog: StandardPoolCatalog
    ) async throws -> GachaGameAnalysisSnapshot<ZZZPool, ZZZPoolSummary> {
        let allRecords = try await zzzStore.fetchAllRecords(uid: profile.uid)
        let grouped = Dictionary(grouping: allRecords, by: \.pool)
        let orderedPools: [(pool: ZZZPool, title: String, primary: Bool)] = [
            (.exclusive, String(localized: .poolZzzExclusive), true),
            (.wEngine, String(localized: .poolZzzWengine), true),
            (.bangboo, String(localized: .poolZzzBangboo), true),
            (.standard, String(localized: .poolZzzStable), true),
        ]
        var summaries: [ZZZPool: ZZZPoolSummary] = [:]
        var chips: [GachaPoolStripItem] = []
        for spec in orderedPools {
            let s = await ZZZPityAnalyzer.analyze(
                pool: spec.pool,
                orderedRecords: grouped[spec.pool] ?? [],
                catalog: catalog
            )
            summaries[spec.pool] = s
            chips.append(
                GachaPoolStripItem(
                    id: spec.pool.rawValue,
                    title: spec.title,
                    currentPity: s.currentPity,
                    hardPity: s.hardPity,
                    softPityStart: s.softPityStart,
                    totalPulls: s.totalPulls,
                    isGuaranteed: s.nextIsGuaranteed,
                    isPrimary: spec.primary
                )
            )
        }
        let sortedChips = Self.sortPoolChips(chips)
        let latest = summaries.values.flatMap(\.sRankEntries).max { lhs, rhs in
            if lhs.record.time != rhs.record.time {
                return lhs.record.time < rhs.record.time
            }
            return GachaPaginationRunner.compareNumericRecordID(lhs.record.recordID, rhs.record.recordID)
                == .orderedAscending
        }
        let totalTop = summaries.values.reduce(0) { $0 + $1.sRankEntries.count }
        let digest = Self.makeHubDigest(
            sortedChips: sortedChips,
            totalPulls: allRecords.count,
            topCount: totalTop,
            topLabel: String(localized: .gachaRankS),
            latestName: latest?.record.name,
            latestCost: latest?.pullCost,
            latestTime: latest?.record.time,
            lastSyncedAt: profile.lastSyncedAt
        )
        return GachaGameAnalysisSnapshot(summariesByPool: summaries, poolStripItems: sortedChips, hubDigest: digest)
    }

    private static func makeHubDigest(
        sortedChips: [GachaPoolStripItem],
        totalPulls: Int,
        topCount: Int,
        topLabel: String,
        latestName: String?,
        latestCost: Int?,
        latestTime: String?,
        lastSyncedAt: Date?
    ) -> GachaHubDigest {
        GachaHubDigest(
            totalPulls: totalPulls,
            topCount: topCount,
            topLabel: topLabel,
            featuredPools: Array(sortedChips.prefix(2)),
            latestTopItemName: latestName,
            latestTopItemCost: latestCost,
            latestTopItemDate: latestTime.map { String($0.prefix(10)) },
            lastSyncedAt: lastSyncedAt
        )
    }

    private static func sortPoolChips(_ chips: [GachaPoolStripItem]) -> [GachaPoolStripItem] {
        let primaryOrNonEmpty = chips.filter { $0.isPrimary || $0.totalPulls > 0 }
        let secondaryEmpty = chips.filter { !$0.isPrimary && $0.totalPulls == 0 }
        return primaryOrNonEmpty + secondaryEmpty
    }

    /// 合并本地抽卡档案与绑定角色，自动回填离线 UIGF 档案的昵称、区服与账号归属。
    public func loadMergedProfiles(roles: [GameRole]) async throws -> [GachaProfile] {
        var merged: [GachaProfile] = []
        merged.append(contentsOf: try await genshinStore.profiles())
        merged.append(contentsOf: try await starRailStore.profiles())
        merged.append(contentsOf: try await zzzStore.profiles())

        let roleByKey = Dictionary(
            roles.map { ("\($0.game.rawValue):\($0.uid)", $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for index in merged.indices {
            let key = "\(merged[index].game.rawValue):\(merged[index].uid)"
            if let role = roleByKey[key] {
                if merged[index].accountID == nil {
                    merged[index].accountID = role.accountID
                }
                let currentName = merged[index].nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                if currentName.isEmpty || currentName == merged[index].uid, !role.nickname.isEmpty {
                    merged[index].nickname = role.nickname
                }
                if merged[index].regionCode.isEmpty {
                    merged[index].regionCode = role.regionCode
                }
            }
        }

        let existingKeys = Set(merged.map { "\($0.game.rawValue):\($0.uid)" })
        for role in roles where GameManifest.availableSections(for: role.game).contains(.gacha) {
            let key = "\(role.game.rawValue):\(role.uid)"
            if !existingKeys.contains(key) {
                merged.append(
                    GachaProfile(
                        game: role.game,
                        uid: role.uid,
                        accountID: role.accountID,
                        regionCode: role.regionCode,
                        regionTimeZone: GachaProfile.defaultTimeZoneOffset(for: role.regionCode),
                        nickname: role.nickname
                    )
                )
            }
        }
        return merged
    }

    public func exportUIGFv4Data() async throws -> Data {
        var bundle = GachaArchiveBundle()
        for profile in try await genshinStore.profiles() {
            let records = try await genshinStore.fetchAllRecords(uid: profile.uid)
            if !records.isEmpty {
                bundle.genshin.append(.init(profile: profile, records: records))
            }
        }
        for profile in try await starRailStore.profiles() {
            let records = try await starRailStore.fetchAllRecords(uid: profile.uid)
            if !records.isEmpty {
                bundle.starRail.append(.init(profile: profile, records: records))
            }
        }
        for profile in try await zzzStore.profiles() {
            let records = try await zzzStore.fetchAllRecords(uid: profile.uid)
            if !records.isEmpty {
                bundle.zzz.append(.init(profile: profile, records: records))
            }
        }
        return try await UIGFv4ArchiveCodec.encodeV4(bundle)
    }

    public func importArchiveData(_ data: Data) async throws -> Int {
        let bundle = try await UIGFv4ArchiveCodec.decode(data)
        let existingGenshin = Dictionary(
            (try await genshinStore.profiles()).map { ($0.uid, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let existingStarRail = Dictionary(
            (try await starRailStore.profiles()).map { ($0.uid, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let existingZZZ = Dictionary(
            (try await zzzStore.profiles()).map { ($0.uid, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var added = 0
        for slice in bundle.genshin {
            try await genshinStore.upsertProfile(
                Self.mergeImportedProfile(slice.profile, existing: existingGenshin[slice.profile.uid]))
            added += try await genshinStore.insertRecords(slice.records)
        }
        for slice in bundle.starRail {
            try await starRailStore.upsertProfile(
                Self.mergeImportedProfile(slice.profile, existing: existingStarRail[slice.profile.uid]))
            added += try await starRailStore.insertRecords(slice.records)
        }
        for slice in bundle.zzz {
            try await zzzStore.upsertProfile(
                Self.mergeImportedProfile(slice.profile, existing: existingZZZ[slice.profile.uid]))
            added += try await zzzStore.insertRecords(slice.records)
        }
        return added
    }

    /// 合并导入档案与既有档案，保留已绑定的 `accountID`、昵称、区服与同步时间。
    private static func mergeImportedProfile(_ imported: GachaProfile, existing: GachaProfile?) -> GachaProfile {
        guard let existing else { return imported }
        return GachaProfile(
            game: imported.game,
            uid: imported.uid,
            accountID: existing.accountID ?? imported.accountID,
            regionCode: existing.regionCode.isEmpty ? imported.regionCode : existing.regionCode,
            regionTimeZone: imported.regionTimeZone,
            nickname: existing.nickname.isEmpty ? imported.nickname : existing.nickname,
            lastSyncedAt: existing.lastSyncedAt ?? imported.lastSyncedAt
        )
    }
}
