import Foundation

/// 月报收入来源名称本地化映射（绝区零接口返回英文枚举键）。
nonisolated enum LedgerCategoryFormatter {
    static func displayName(
        for rawActionName: String,
        fallback: LocalizedStringResource = .ledgerCategoryOther
    ) -> String {
        let trimmed = rawActionName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return String(localized: fallback)
        }
        switch trimmed {
        case "daily_activity_rewards": return String(localized: .ledgerCategoryDaily)
        case "growth_rewards": return String(localized: .ledgerCategoryGrowth)
        case "shiyu_rewards": return String(localized: .ledgerCategoryShiyu)
        case "mail_rewards": return String(localized: .ledgerCategoryMail)
        case "hollow_rewards": return String(localized: .ledgerCategoryHollow)
        case "event_rewards": return String(localized: .ledgerCategoryEvent)
        case "other_rewards": return String(localized: .ledgerCategoryOther)
        default: return trimmed
        }
    }
}
