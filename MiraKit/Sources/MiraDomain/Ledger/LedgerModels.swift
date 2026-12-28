import Foundation

public enum LedgerCurrencyType: Int, Sendable, CaseIterable, Identifiable, Hashable {
    case primary = 1
    case secondary = 2

    public var id: Int { rawValue }
}

public struct LedgerCategoryShare: Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let actionName: String
    public let amount: Int
    public let percent: Int

    public init(id: String, actionName: String, amount: Int, percent: Int) {
        self.id = id
        self.actionName = actionName
        self.amount = amount
        self.percent = percent
    }
}

public struct LedgerMonthSummary: Sendable, Equatable, Hashable {
    public let game: GameID
    public let uid: String
    public let regionCode: String
    /// 接口原始月份标识（原神如 `"12"`，星铁/绝区零如 `"202612"`）。
    public let currentMonth: String
    public let optionalMonths: [String]
    public let primaryAmount: Int
    public let secondaryAmount: Int
    public let lastMonthPrimaryAmount: Int?
    public let primaryRatePercent: Int?
    public let todayPrimaryAmount: Int?
    public let todaySecondaryAmount: Int?
    public let categories: [LedgerCategoryShare]

    public init(
        game: GameID,
        uid: String,
        regionCode: String,
        currentMonth: String,
        optionalMonths: [String],
        primaryAmount: Int,
        secondaryAmount: Int,
        lastMonthPrimaryAmount: Int? = nil,
        primaryRatePercent: Int? = nil,
        todayPrimaryAmount: Int? = nil,
        todaySecondaryAmount: Int? = nil,
        categories: [LedgerCategoryShare]
    ) {
        self.game = game
        self.uid = uid
        self.regionCode = regionCode
        self.currentMonth = currentMonth
        self.optionalMonths = optionalMonths
        self.primaryAmount = primaryAmount
        self.secondaryAmount = secondaryAmount
        self.lastMonthPrimaryAmount = lastMonthPrimaryAmount
        self.primaryRatePercent = primaryRatePercent
        self.todayPrimaryAmount = todayPrimaryAmount
        self.todaySecondaryAmount = todaySecondaryAmount
        self.categories = categories
    }

    /// 环比徽标：上月为 0 时用净增量替代失真百分比；超 999% 时收敛为 `+999%+`。
    public struct MonthOverMonthBadge: Sendable, Equatable, Hashable {
        public let deltaText: String
        public let isPositive: Bool

        public init(deltaText: String, isPositive: Bool) {
            self.deltaText = deltaText
            self.isPositive = isPositive
        }
    }

    public var monthOverMonthBadge: MonthOverMonthBadge? {
        if let last = lastMonthPrimaryAmount {
            if last <= 0 {
                guard primaryAmount > 0 else { return nil }
                return MonthOverMonthBadge(deltaText: "+\(primaryAmount.formatted())", isPositive: true)
            }
            let computed = Int((Double(primaryAmount - last) / Double(last) * 100.0).rounded())
            if computed > 999 {
                return MonthOverMonthBadge(deltaText: "+999%+", isPositive: true)
            }
            if computed < -999 {
                return MonthOverMonthBadge(deltaText: "-999%+", isPositive: false)
            }
            let sign = computed >= 0 ? "+" : ""
            return MonthOverMonthBadge(deltaText: "\(sign)\(computed)%", isPositive: computed >= 0)
        }

        if let rate = primaryRatePercent {
            if rate > 999 {
                return MonthOverMonthBadge(deltaText: "+999%+", isPositive: true)
            }
            if rate < -999 {
                return MonthOverMonthBadge(deltaText: "-999%+", isPositive: false)
            }
            let sign = rate >= 0 ? "+" : ""
            return MonthOverMonthBadge(deltaText: "\(sign)\(rate)%", isPositive: rate >= 0)
        }
        return nil
    }

    /// 原石 / 星琼 / 菲林均为 160 换 1 抽，折算当月主货币等效抽数。
    public var estimatedPulls: Int {
        max(0, primaryAmount / 160)
    }
}

public struct LedgerDetailEntry: Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let actionName: String
    public let amount: Int
    public let time: String

    public init(id: String, actionName: String, amount: Int, time: String) {
        self.id = id
        self.actionName = actionName
        self.amount = amount
        self.time = time
    }
}

public struct LedgerDetailPage: Sendable, Equatable {
    public let entries: [LedgerDetailEntry]
    public let hasMore: Bool

    public init(entries: [LedgerDetailEntry], hasMore: Bool) {
        self.entries = entries
        self.hasMore = hasMore
    }
}

public protocol LedgerServing: Sendable {
    func fetchMonthSummary(role: GameRole, month: String?) async throws -> LedgerMonthSummary
    func fetchMonthDetail(
        role: GameRole,
        month: String,
        currencyType: LedgerCurrencyType,
        page: Int,
        pageSize: Int
    ) async throws -> LedgerDetailPage
}
