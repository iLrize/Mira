import Foundation
import MiraDomain

public struct DemoLedgerService: LedgerServing, Sendable {
    public init() {}

    public func fetchMonthSummary(role: GameRole, month: String?) async throws -> LedgerMonthSummary {
        try await Task.sleep(for: .milliseconds(200))
        switch role.game {
        case .genshin:
            let resolvedMonth = (month?.isEmpty == false ? month : nil) ?? "12"
            let scale = resolvedMonth == "11" ? 0.85 : (resolvedMonth == "10" ? 0.92 : 1.0)
            let primogems = Int((11_420.0 * scale).rounded())
            return LedgerMonthSummary(
                game: .genshin,
                uid: role.uid,
                regionCode: role.regionCode,
                currentMonth: resolvedMonth,
                optionalMonths: ["10", "11", "12"],
                primaryAmount: primogems,
                secondaryAmount: Int((4_820_000.0 * scale).rounded()),
                lastMonthPrimaryAmount: 9_680,
                primaryRatePercent: resolvedMonth == "12" ? 18 : -7,
                todayPrimaryAmount: 160,
                todaySecondaryAmount: 125_000,
                categories: [
                    LedgerCategoryShare(
                        id: "event",
                        actionName: String(localized: .demoLedgerGiEvent),
                        amount: Int(Double(primogems) * 0.34),
                        percent: 34
                    ),
                    LedgerCategoryShare(
                        id: "daily",
                        actionName: String(localized: .demoLedgerGiDaily),
                        amount: Int(Double(primogems) * 0.24),
                        percent: 24
                    ),
                    LedgerCategoryShare(
                        id: "abyss",
                        actionName: String(localized: .demoLedgerGiAbyss),
                        amount: Int(Double(primogems) * 0.19),
                        percent: 19
                    ),
                    LedgerCategoryShare(
                        id: "explore",
                        actionName: String(localized: .demoLedgerGiExplore),
                        amount: Int(Double(primogems) * 0.14),
                        percent: 14
                    ),
                    LedgerCategoryShare(
                        id: "mail",
                        actionName: String(localized: .demoLedgerGiMail),
                        amount: Int(Double(primogems) * 0.09),
                        percent: 9
                    ),
                ]
            )

        case .starRail:
            let resolvedMonth = (month?.isEmpty == false ? month : nil) ?? "202612"
            let hcoin = resolvedMonth == "202611" ? 10_240 : 12_680
            return LedgerMonthSummary(
                game: .starRail,
                uid: role.uid,
                regionCode: role.regionCode,
                currentMonth: resolvedMonth,
                optionalMonths: ["202610", "202611", "202612"],
                primaryAmount: hcoin,
                secondaryAmount: 15,
                lastMonthPrimaryAmount: 10_240,
                primaryRatePercent: resolvedMonth == "202612" ? 24 : -5,
                todayPrimaryAmount: 150,
                todaySecondaryAmount: 1,
                categories: [
                    LedgerCategoryShare(
                        id: "event",
                        actionName: String(localized: .demoLedgerHsrEvent),
                        amount: Int(Double(hcoin) * 0.32),
                        percent: 32
                    ),
                    LedgerCategoryShare(
                        id: "endgame",
                        actionName: String(localized: .demoLedgerHsrEndgame),
                        amount: Int(Double(hcoin) * 0.26),
                        percent: 26
                    ),
                    LedgerCategoryShare(
                        id: "daily",
                        actionName: String(localized: .demoLedgerHsrDaily),
                        amount: Int(Double(hcoin) * 0.22),
                        percent: 22
                    ),
                    LedgerCategoryShare(
                        id: "sim",
                        actionName: String(localized: .demoLedgerHsrSim),
                        amount: Int(Double(hcoin) * 0.12),
                        percent: 12
                    ),
                    LedgerCategoryShare(
                        id: "mail",
                        actionName: String(localized: .demoLedgerHsrMail),
                        amount: Int(Double(hcoin) * 0.08),
                        percent: 8
                    ),
                ]
            )

        case .zzz:
            let resolvedMonth = (month?.isEmpty == false ? month : nil) ?? "202612"
            let polychrome = resolvedMonth == "202611" ? 9_860 : 11_940
            return LedgerMonthSummary(
                game: .zzz,
                uid: role.uid,
                regionCode: role.regionCode,
                currentMonth: resolvedMonth,
                optionalMonths: ["202610", "202611", "202612"],
                primaryAmount: polychrome,
                secondaryAmount: 18,
                lastMonthPrimaryAmount: 9_860,
                primaryRatePercent: resolvedMonth == "202612" ? 21 : -4,
                todayPrimaryAmount: 60,
                todaySecondaryAmount: 0,
                categories: [
                    LedgerCategoryShare(
                        id: "event",
                        actionName: String(localized: .demoLedgerZzzEvent),
                        amount: Int(Double(polychrome) * 0.36),
                        percent: 36
                    ),
                    LedgerCategoryShare(
                        id: "shiyu",
                        actionName: String(localized: .demoLedgerZzzShiyu),
                        amount: Int(Double(polychrome) * 0.25),
                        percent: 25
                    ),
                    LedgerCategoryShare(
                        id: "daily",
                        actionName: String(localized: .demoLedgerZzzDaily),
                        amount: Int(Double(polychrome) * 0.21),
                        percent: 21
                    ),
                    LedgerCategoryShare(
                        id: "hollow",
                        actionName: String(localized: .demoLedgerZzzHollow),
                        amount: Int(Double(polychrome) * 0.18),
                        percent: 18
                    ),
                ]
            )

        default:
            throw MiraError.noGameRole
        }
    }

    public func fetchMonthDetail(
        role: GameRole,
        month: String,
        currencyType: LedgerCurrencyType,
        page: Int,
        pageSize: Int
    ) async throws -> LedgerDetailPage {
        try await Task.sleep(for: .milliseconds(150))
        guard page == 1 else {
            return LedgerDetailPage(entries: [], hasMore: false)
        }
        let unitMultiplier = currencyType == .primary ? 1 : (role.game == .genshin ? 1_000 : 1)
        return LedgerDetailPage(
            entries: [
                LedgerDetailEntry(
                    id: "demo-1-\(currencyType.rawValue)",
                    actionName: role.game == .genshin
                        ? String(localized: .demoLedgerDetailGiDaily)
                        : (role.game == .starRail
                            ? String(localized: .demoLedgerDetailHsrDaily)
                            : String(localized: .demoLedgerDetailZzzDaily)),
                    amount: 60 * unitMultiplier,
                    time: "2026-12-28 08:15:00"
                ),
                LedgerDetailEntry(
                    id: "demo-2-\(currencyType.rawValue)",
                    actionName: role.game == .genshin
                        ? String(localized: .demoLedgerDetailGiEvent)
                        : (role.game == .starRail
                            ? String(localized: .demoLedgerDetailHsrEvent)
                            : String(localized: .demoLedgerDetailZzzEvent)),
                    amount: 420 * unitMultiplier,
                    time: "2026-12-26 20:40:00"
                ),
                LedgerDetailEntry(
                    id: "demo-3-\(currencyType.rawValue)",
                    actionName: role.game == .genshin
                        ? String(localized: .demoLedgerDetailGiEndgame)
                        : (role.game == .starRail
                            ? String(localized: .demoLedgerDetailHsrEndgame)
                            : String(localized: .demoLedgerDetailZzzEndgame)),
                    amount: 800 * unitMultiplier,
                    time: "2026-12-16 12:05:00"
                ),
            ],
            hasMore: false
        )
    }
}
