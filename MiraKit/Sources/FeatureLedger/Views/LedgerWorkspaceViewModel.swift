import Foundation
import MiraDomain
import MiraUI
import Observation

/// 单游戏资源月报 ViewModel，按 `(game, uid, month)` 缓存汇总以减少重复请求。
@MainActor
@Observable
public final class LedgerWorkspaceViewModel {
    public var selectedGame: GameID = .genshin
    public var currentRole: GameRole?
    public var availability: FeatureAvailability<LedgerAvailabilityReason> = .unavailable(
        reason: .noBoundRole,
        canUpgradeByQR: false
    )

    public var selectedMonth: String = ""
    public var summary: LedgerMonthSummary?
    public var selectedCurrencyType: LedgerCurrencyType = .primary
    public var detailEntries: [LedgerDetailEntry] = []
    public var hasMoreDetails = false

    public var isLoadingSummary = false
    public var isLoadingDetails = false
    public var errorPresentation: ErrorPresentation?

    private struct CachedSummary {
        let summary: LedgerMonthSummary
        let fetchedAt: Date
        let shanghaiDay: String
    }

    private let service: any LedgerServing
    private var summaryCache: [String: CachedSummary] = [:]
    private let cacheTTLSeconds: TimeInterval = 600
    private var detailPage = 1
    private let pageSize = 20
    /// 递增代际号，丢弃切换后迟到的旧响应。
    private var summaryGeneration: UInt64 = 0
    private var detailGeneration: UInt64 = 0

    public init(service: any LedgerServing) {
        self.service = service
    }

    public func syncContext(game: GameID, role: GameRole?) async {
        let contextChanged =
            selectedGame != game || currentRole?.uid != role?.uid || currentRole?.accountID != role?.accountID
        selectedGame = game
        currentRole = role
        availability = LedgerAvailabilityEvaluator.evaluate(game: game, role: role)

        guard case .available = availability, let role else {
            summaryGeneration &+= 1
            detailGeneration &+= 1
            isLoadingSummary = false
            isLoadingDetails = false
            summary = nil
            detailEntries = []
            hasMoreDetails = false
            errorPresentation = nil
            return
        }

        if contextChanged {
            summaryGeneration &+= 1
            detailGeneration &+= 1
            isLoadingSummary = false
            isLoadingDetails = false
            selectedMonth = ""
            selectedCurrencyType = .primary
            summary = nil
            detailEntries = []
            detailPage = 1
            hasMoreDetails = false
            errorPresentation = nil
        }

        let cacheKey = makeCacheKey(role: role, month: selectedMonth)
        if let cached = freshCachedSummary(forKey: cacheKey) {
            summary = cached
            if selectedMonth.isEmpty {
                selectedMonth = cached.currentMonth
            }
            errorPresentation = nil
            return
        }

        _ = await loadSummary(role: role, month: selectedMonth.isEmpty ? nil : selectedMonth, force: false)
    }

    public func refreshCurrentMonth() async {
        guard case .available = availability, let role = currentRole else {
            return
        }
        let succeeded = await loadSummary(
            role: role,
            month: selectedMonth.isEmpty ? nil : selectedMonth,
            force: true
        )
        // 月度汇总失败或期间已切换上下文时严禁继续打 detail 接口（否则绝区零会报 -1 param error）。
        if succeeded && currentRole?.uid == role.uid && selectedGame == role.game {
            await loadDetails(reset: true)
        }
    }

    public func selectMonth(_ month: String) async {
        guard case .available = availability, let role = currentRole, month != selectedMonth else {
            return
        }
        selectedMonth = month
        detailGeneration &+= 1
        isLoadingDetails = false
        detailEntries = []
        detailPage = 1
        hasMoreDetails = false
        let succeeded = await loadSummary(role: role, month: month, force: false)
        if succeeded && currentRole?.uid == role.uid && selectedMonth == month {
            await loadDetails(reset: true)
        }
    }

    public func selectCurrencyType(_ type: LedgerCurrencyType) async {
        guard type != selectedCurrencyType else {
            return
        }
        selectedCurrencyType = type
        await loadDetails(reset: true)
    }

    public func loadDetails(reset: Bool) async {
        guard case .available = availability, let role = currentRole else {
            return
        }
        let targetMonth = selectedMonth.isEmpty ? (summary?.currentMonth ?? "") : selectedMonth
        guard isValidMonth(targetMonth, for: role.game) else {
            return
        }
        if reset {
            detailGeneration &+= 1
            detailPage = 1
            detailEntries = []
            hasMoreDetails = false
        } else if !hasMoreDetails || isLoadingDetails {
            return
        }

        let generation = detailGeneration
        let targetCurrency = selectedCurrencyType
        isLoadingDetails = true
        defer {
            if generation == detailGeneration {
                isLoadingDetails = false
            }
        }

        do {
            let pageResult = try await service.fetchMonthDetail(
                role: role,
                month: targetMonth,
                currencyType: targetCurrency,
                page: detailPage,
                pageSize: pageSize
            )
            guard generation == detailGeneration,
                currentRole?.uid == role.uid,
                selectedCurrencyType == targetCurrency
            else {
                return
            }
            if reset {
                detailEntries = pageResult.entries
            } else {
                detailEntries.append(contentsOf: pageResult.entries)
            }
            hasMoreDetails = pageResult.hasMore
            detailPage += 1
        } catch is CancellationError {
            return
        } catch {
            guard generation == detailGeneration else { return }
            MiraLog.ledger.error(
                "Failed to fetch ledger detail game=\(role.game.rawValue, privacy: .public) detail=\(error.localizedDescription, privacy: .public)"
            )
            errorPresentation = ErrorPresentationMapper.map(error)
        }
    }

    @discardableResult
    private func loadSummary(role: GameRole, month: String?, force: Bool) async -> Bool {
        let lookupMonth = month ?? ""
        let key = makeCacheKey(role: role, month: lookupMonth)
        if !force, let cached = freshCachedSummary(forKey: key) {
            summary = cached
            if selectedMonth.isEmpty {
                selectedMonth = cached.currentMonth
            }
            errorPresentation = nil
            return true
        }

        summaryGeneration &+= 1
        let generation = summaryGeneration
        isLoadingSummary = true
        defer {
            if generation == summaryGeneration {
                isLoadingSummary = false
            }
        }

        do {
            let fetched = try await service.fetchMonthSummary(role: role, month: month)
            let now = Date()
            let cachedEntry = CachedSummary(
                summary: fetched,
                fetchedAt: now,
                shanghaiDay: MiHoYoClock.shanghaiDateString(for: now)
            )
            if lookupMonth.isEmpty {
                summaryCache[makeCacheKey(role: role, month: "")] = cachedEntry
            }
            summaryCache[makeCacheKey(role: role, month: fetched.currentMonth)] = cachedEntry
            guard generation == summaryGeneration,
                currentRole?.uid == role.uid,
                selectedGame == role.game
            else {
                return false
            }
            summary = fetched
            selectedMonth = fetched.currentMonth
            errorPresentation = nil
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard generation == summaryGeneration else { return false }
            MiraLog.ledger.error(
                "Failed to fetch ledger summary game=\(role.game.rawValue, privacy: .public) detail=\(error.localizedDescription, privacy: .public)"
            )
            errorPresentation = ErrorPresentationMapper.map(error)
            return false
        }
    }

    private func isValidMonth(_ month: String, for game: GameID) -> Bool {
        let trimmed = month.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        switch game {
        case .genshin:
            return Int(trimmed) != nil
        case .starRail, .zzz:
            return trimmed.count == 6 && Int(trimmed) != nil
        default:
            return true
        }
    }

    private func freshCachedSummary(forKey key: String, now: Date = Date()) -> LedgerMonthSummary? {
        guard let entry = summaryCache[key] else { return nil }
        let today = MiHoYoClock.shanghaiDateString(for: now)
        guard entry.shanghaiDay == today, now.timeIntervalSince(entry.fetchedAt) < cacheTTLSeconds else {
            summaryCache.removeValue(forKey: key)
            return nil
        }
        return entry.summary
    }

    private func makeCacheKey(role: GameRole, month: String) -> String {
        "\(role.game.rawValue):\(role.uid):\(month)"
    }
}
