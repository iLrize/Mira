import Foundation
import MiraDomain

/// 兼容服务端同名字段在数值与字符串间切换的轻量解码器（如 `uid`、`data_month`、`optional_month[]`）。
nonisolated struct FlexibleText: Decodable, Sendable, Hashable {
    let stringValue: String

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self.stringValue = str
        } else if let intVal = try? container.decode(Int.self) {
            self.stringValue = String(intVal)
        } else if let int64Val = try? container.decode(Int64.self) {
            self.stringValue = String(int64Val)
        } else {
            self.stringValue = ""
        }
    }
}

nonisolated struct LedgerGroupItemDTO: Decodable, Sendable {
    let actionID: FlexibleText?
    let action: String?
    let actionName: String?
    let dataName: String?
    let num: Int?
    let count: Int?
    let percent: Int?

    enum CodingKeys: String, CodingKey {
        case actionID = "action_id"
        case action
        case actionName = "action_name"
        case dataName = "data_name"
        case num
        case count
        case percent
    }

    var resolvedName: String {
        let candidates = [actionName, action, dataName]
        return candidates.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? ""
    }

    var resolvedAmount: Int {
        num ?? count ?? 0
    }
}

// MARK: - 原神（旅行者札记）DTO

nonisolated struct GenshinLedgerInfoDTO: Decodable, Sendable {
    nonisolated struct DayData: Decodable, Sendable {
        let currentPrimogems: Int?
        let currentMora: Int?

        enum CodingKeys: String, CodingKey {
            case currentPrimogems = "current_primogems"
            case currentMora = "current_mora"
        }
    }

    nonisolated struct MonthData: Decodable, Sendable {
        let currentPrimogems: Int?
        let currentMora: Int?
        let lastPrimogems: Int?
        let primogemsRate: Int?
        let groupBy: [LedgerGroupItemDTO]?

        enum CodingKeys: String, CodingKey {
            case currentPrimogems = "current_primogems"
            case currentMora = "current_mora"
            case lastPrimogems = "last_primogems"
            case primogemsRate = "primogems_rate"
            case groupBy = "group_by"
        }
    }

    let uid: FlexibleText?
    let region: String?
    let dataMonth: FlexibleText?
    let optionalMonth: [FlexibleText]?
    let dayData: DayData?
    let monthData: MonthData?

    enum CodingKeys: String, CodingKey {
        case uid
        case region
        case dataMonth = "data_month"
        case optionalMonth = "optional_month"
        case dayData = "day_data"
        case monthData = "month_data"
    }

    func toDomain(role: GameRole) -> LedgerMonthSummary {
        let categories = mapCategories(monthData?.groupBy ?? [])
        return LedgerMonthSummary(
            game: .genshin,
            uid: uid?.stringValue.isEmpty == false ? (uid?.stringValue ?? role.uid) : role.uid,
            regionCode: region ?? role.regionCode,
            currentMonth: dataMonth?.stringValue ?? "",
            optionalMonths: (optionalMonth ?? []).map(\.stringValue).filter { !$0.isEmpty },
            primaryAmount: monthData?.currentPrimogems ?? 0,
            secondaryAmount: monthData?.currentMora ?? 0,
            lastMonthPrimaryAmount: monthData?.lastPrimogems,
            primaryRatePercent: monthData?.primogemsRate,
            todayPrimaryAmount: dayData?.currentPrimogems,
            todaySecondaryAmount: dayData?.currentMora,
            categories: categories
        )
    }
}

// MARK: - 崩坏：星穹铁道（开拓月历）DTO

nonisolated struct StarRailLedgerInfoDTO: Decodable, Sendable {
    nonisolated struct DayData: Decodable, Sendable {
        let currentHcoin: Int?
        let currentRailsPass: Int?

        enum CodingKeys: String, CodingKey {
            case currentHcoin = "current_hcoin"
            case currentRailsPass = "current_rails_pass"
        }
    }

    nonisolated struct MonthData: Decodable, Sendable {
        let currentHcoin: Int?
        let currentRailsPass: Int?
        let lastHcoin: Int?
        let hcoinRate: Int?
        let groupBy: [LedgerGroupItemDTO]?

        enum CodingKeys: String, CodingKey {
            case currentHcoin = "current_hcoin"
            case currentRailsPass = "current_rails_pass"
            case lastHcoin = "last_hcoin"
            case hcoinRate = "hcoin_rate"
            case groupBy = "group_by"
        }
    }

    let uid: FlexibleText?
    let region: String?
    let dataMonth: FlexibleText?
    let optionalMonth: [FlexibleText]?
    let dayData: DayData?
    let monthData: MonthData?

    enum CodingKeys: String, CodingKey {
        case uid
        case region
        case dataMonth = "data_month"
        case optionalMonth = "optional_month"
        case dayData = "day_data"
        case monthData = "month_data"
    }

    func toDomain(role: GameRole) -> LedgerMonthSummary {
        let categories = mapCategories(monthData?.groupBy ?? [])
        return LedgerMonthSummary(
            game: .starRail,
            uid: uid?.stringValue.isEmpty == false ? (uid?.stringValue ?? role.uid) : role.uid,
            regionCode: region ?? role.regionCode,
            currentMonth: dataMonth?.stringValue ?? "",
            optionalMonths: (optionalMonth ?? []).map(\.stringValue).filter { !$0.isEmpty },
            primaryAmount: monthData?.currentHcoin ?? 0,
            secondaryAmount: monthData?.currentRailsPass ?? 0,
            lastMonthPrimaryAmount: monthData?.lastHcoin,
            primaryRatePercent: monthData?.hcoinRate,
            todayPrimaryAmount: dayData?.currentHcoin,
            todaySecondaryAmount: dayData?.currentRailsPass,
            categories: categories
        )
    }
}

// MARK: - 绝区零（绳网月报）DTO

nonisolated struct ZZZLedgerInfoDTO: Decodable, Sendable {
    nonisolated struct CurrencySummaryItem: Decodable, Sendable {
        let dataType: String?
        let dataName: String?
        let count: Int?
        let num: Int?

        enum CodingKeys: String, CodingKey {
            case dataType = "data_type"
            case dataName = "data_name"
            case count
            case num
        }
    }

    nonisolated struct MonthData: Decodable, Sendable {
        let list: [CurrencySummaryItem]?
        let incomeComponents: [LedgerGroupItemDTO]?
        let groupBy: [LedgerGroupItemDTO]?
        let currentPolychrome: Int?
        let currentBoopon: Int?

        enum CodingKeys: String, CodingKey {
            case list
            case incomeComponents = "income_components"
            case groupBy = "group_by"
            case currentPolychrome = "current_polychrome"
            case currentBoopon = "current_boopon"
        }
    }

    let uid: FlexibleText?
    let region: String?
    let currentMonth: FlexibleText?
    let dataMonth: FlexibleText?
    let optionalMonth: [FlexibleText]?
    let monthData: MonthData?

    enum CodingKeys: String, CodingKey {
        case uid
        case region
        case currentMonth = "current_month"
        case dataMonth = "data_month"
        case optionalMonth = "optional_month"
        case monthData = "month_data"
    }

    func toDomain(role: GameRole) -> LedgerMonthSummary {
        let currencyItems = monthData?.list ?? []
        let polychromeFromList = currencyItems.first { item in
            let type = item.dataType?.lowercased() ?? ""
            let name = item.dataName ?? ""
            return type.contains("polychrome") || name.contains("菲林")
        }
        let booponFromList = currencyItems.first { item in
            let type = item.dataType?.lowercased() ?? ""
            let name = item.dataName ?? ""
            return type.contains("boopon") || name.contains("邦布")
        }

        let primary = monthData?.currentPolychrome ?? polychromeFromList?.count ?? polychromeFromList?.num ?? 0
        let secondary = monthData?.currentBoopon ?? booponFromList?.count ?? booponFromList?.num ?? 0
        let rawCategories = monthData?.incomeComponents ?? monthData?.groupBy ?? []
        let resolvedMonth =
            [dataMonth?.stringValue, currentMonth?.stringValue]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""

        return LedgerMonthSummary(
            game: .zzz,
            uid: uid?.stringValue.isEmpty == false ? (uid?.stringValue ?? role.uid) : role.uid,
            regionCode: region ?? role.regionCode,
            currentMonth: resolvedMonth,
            optionalMonths: (optionalMonth ?? []).map(\.stringValue).filter { !$0.isEmpty },
            primaryAmount: primary,
            secondaryAmount: secondary,
            lastMonthPrimaryAmount: nil,
            primaryRatePercent: nil,
            todayPrimaryAmount: nil,
            todaySecondaryAmount: nil,
            categories: mapCategories(rawCategories)
        )
    }
}

// MARK: - 通用收支明细 DTO

nonisolated struct LedgerDetailResponseDTO: Decodable, Sendable {
    nonisolated struct EntryDTO: Decodable, Sendable {
        let actionID: FlexibleText?
        let name: String?
        let actionName: String?
        let action: String?
        let time: String?
        let date: String?
        let num: Int?

        enum CodingKeys: String, CodingKey {
            case actionID = "action_id"
            case name
            case actionName = "action_name"
            case action
            case time
            case date
            case num
        }

        func toDomain(page: Int, index: Int) -> LedgerDetailEntry {
            let resolvedRaw =
                [actionName, name, action]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? ""
            let resolvedTime = time ?? date ?? ""
            return LedgerDetailEntry(
                id: "p\(page)-\(index)-\(resolvedTime)-\(actionID?.stringValue ?? "")-\(num ?? 0)",
                actionName: resolvedRaw,
                amount: num ?? 0,
                time: resolvedTime
            )
        }
    }

    let list: [EntryDTO]?

    func toDomain(page: Int = 1, pageSize: Int) -> LedgerDetailPage {
        let mapped = (list ?? []).enumerated().map { index, item in
            item.toDomain(page: page, index: index)
        }
        return LedgerDetailPage(entries: mapped, hasMore: mapped.count >= pageSize)
    }
}

private nonisolated func mapCategories(_ raw: [LedgerGroupItemDTO]) -> [LedgerCategoryShare] {
    let total = max(1, raw.reduce(0) { $0 + max(0, $1.resolvedAmount) })
    return raw.enumerated().map { index, item in
        let amount = item.resolvedAmount
        let percent = item.percent ?? Int((Double(max(0, amount)) / Double(total) * 100.0).rounded())
        return LedgerCategoryShare(
            id: item.actionID?.stringValue ?? "\(index)-\(item.resolvedName)",
            actionName: item.resolvedName,
            amount: amount,
            percent: percent
        )
    }
    .sorted { $0.amount > $1.amount }
}
