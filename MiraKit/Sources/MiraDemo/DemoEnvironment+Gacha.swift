import Foundation
import MiraDomain

extension DemoEnvironment: GenshinGachaStoring, StarRailGachaStoring, ZZZGachaStoring {
    public func profiles() async throws -> [GachaProfile] {
        Array(gachaProfiles.values)
    }

    public func upsertProfile(_ profile: GachaProfile) async throws {
        gachaProfiles["\(profile.game.rawValue):\(profile.uid)"] = profile
    }

    public func latestRecordID(uid: String, pool: GenshinPool) async throws -> String? {
        genshinRecords[uid]?.filter { $0.pool == pool }.last?.recordID
    }

    public func insertRecords(_ records: [GenshinGachaRecord]) async throws -> Int {
        guard let uid = records.first?.uid else {
            return 0
        }
        var current = genshinRecords[uid] ?? []
        let existingIDs = Set(current.map(\.recordID))
        let novel = records.filter { !existingIDs.contains($0.recordID) }
        current.append(contentsOf: novel)
        genshinRecords[uid] = current
        return novel.count
    }

    public func fetchRecords(uid: String, pool: GenshinPool) async throws -> [GenshinGachaRecord] {
        (genshinRecords[uid] ?? []).filter { $0.pool == pool }
    }

    public func fetchAllRecords(uid: String) async throws -> [GenshinGachaRecord] {
        genshinRecords[uid] ?? []
    }

    public func latestRecordID(uid: String, pool: StarRailPool) async throws -> String? {
        starRailRecords[uid]?.filter { $0.pool == pool }.last?.recordID
    }

    public func insertRecords(_ records: [StarRailGachaRecord]) async throws -> Int {
        guard let uid = records.first?.uid else {
            return 0
        }
        var current = starRailRecords[uid] ?? []
        let existingIDs = Set(current.map(\.recordID))
        let novel = records.filter { !existingIDs.contains($0.recordID) }
        current.append(contentsOf: novel)
        starRailRecords[uid] = current
        return novel.count
    }

    public func fetchRecords(uid: String, pool: StarRailPool) async throws -> [StarRailGachaRecord] {
        (starRailRecords[uid] ?? []).filter { $0.pool == pool }
    }

    public func fetchAllRecords(uid: String) async throws -> [StarRailGachaRecord] {
        starRailRecords[uid] ?? []
    }

    public func latestRecordID(uid: String, pool: ZZZPool) async throws -> String? {
        zzzRecords[uid]?.filter { $0.pool == pool }.last?.recordID
    }

    public func insertRecords(_ records: [ZZZGachaRecord]) async throws -> Int {
        guard let uid = records.first?.uid else {
            return 0
        }
        var current = zzzRecords[uid] ?? []
        let existingIDs = Set(current.map(\.recordID))
        let novel = records.filter { !existingIDs.contains($0.recordID) }
        current.append(contentsOf: novel)
        zzzRecords[uid] = current
        return novel.count
    }

    public func fetchRecords(uid: String, pool: ZZZPool) async throws -> [ZZZGachaRecord] {
        (zzzRecords[uid] ?? []).filter { $0.pool == pool }
    }

    public func fetchAllRecords(uid: String) async throws -> [ZZZGachaRecord] {
        zzzRecords[uid] ?? []
    }

    public func deleteProfile(uid: String) async throws {
        genshinRecords.removeValue(forKey: uid)
        starRailRecords.removeValue(forKey: uid)
        zzzRecords.removeValue(forKey: uid)
        gachaProfiles = gachaProfiles.filter { $0.value.uid != uid }
    }
}
