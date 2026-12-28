import Foundation
import MiraDomain

/// 角色/档案切换菜单的双行展示数据（主行角色名或账号别名，副行区服与 UID，跨游戏 Hub、抽卡与便笺共用）。
public nonisolated struct RoleSwitcherItem: Sendable, Equatable {
    public let title: String
    public let subtitle: String

    public init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }
}

/// 跨模块共享的领域模型本地化展示格式化器。
public nonisolated enum DomainDisplayFormatter {
    public static func gameName(_ game: GameID) -> String {
        switch game {
        case .honkai2: String(localized: .gameHonkai2)
        case .honkai3: String(localized: .gameHonkai3)
        case .tearsOfThemis: String(localized: .gameTearsOfThemis)
        case .genshin: String(localized: .gameGenshin)
        case .starRail: String(localized: .gameStarRail)
        case .zzz: String(localized: .gameZzz)
        case .petitPlanet: String(localized: .gamePetitPlanet)
        }
    }

    public static func compactGameName(_ game: GameID) -> String {
        switch game {
        case .starRail: String(localized: .gameStarRailCompact)
        default: gameName(game)
        }
    }

    public static func regionName(_ region: AccountRegion) -> String {
        switch region {
        case .cn: String(localized: .regionCn)
        case .os: String(localized: .regionOs)
        }
    }

    /// 内置预设模板按当前系统语言动态本地化。
    public static func deviceTemplateName(_ template: DeviceTemplate) -> String {
        guard template.isPreset else {
            return template.name
        }
        switch template.platform {
        case .ios:
            return String(localized: .deviceTemplatePresetIos)
        case .android:
            return String(localized: .deviceTemplatePresetAndroid)
        }
    }

    public static func checkinLogStatus(_ status: CheckinLogStatus) -> String {
        switch status {
        case .succeeded:
            String(localized: .checkinLogSucceeded)
        case .alreadySigned:
            String(localized: .checkinLogAlreadySigned)
        case .needsCaptcha:
            String(localized: .checkinLogNeedsCaptcha)
        case .failed:
            String(localized: .checkinLogFailed)
        }
    }

    public static func checkinNotificationMode(_ mode: CheckinNotificationMode) -> String {
        switch mode {
        case .all: String(localized: .notificationModeAll)
        case .issuesOnly: String(localized: .notificationModeIssuesOnly)
        case .off: String(localized: .notificationModeOff)
        }
    }

    public static func staminaLeadOption(_ option: StaminaNotificationLeadOption) -> String {
        switch option {
        case .atFull: String(localized: .staminaLeadAtFull)
        case .oneHourBefore: String(localized: .staminaLeadOneHour)
        case .twoHoursBefore: String(localized: .staminaLeadTwoHours)
        }
    }

    public static func ledgerCurrencyName(_ currency: LedgerCurrencyType, game: GameID) -> String {
        switch (game, currency) {
        case (.genshin, .primary): String(localized: .ledgerCurrencyPrimogems)
        case (.genshin, .secondary): String(localized: .ledgerCurrencyMora)
        case (.starRail, .primary): String(localized: .ledgerCurrencyStellarJade)
        case (.starRail, .secondary): String(localized: .ledgerCurrencyStarRailPass)
        case (.zzz, .primary): String(localized: .ledgerCurrencyPolychrome)
        case (.zzz, .secondary): String(localized: .ledgerCurrencyBoopon)
        default:
            currency == .primary
                ? String(localized: .ledgerCurrencyPrimary) : String(localized: .ledgerCurrencySecondary)
        }
    }

    public static func ledgerSectionTitle(for game: GameID) -> String {
        switch game {
        case .genshin: String(localized: .ledgerSectionGenshin)
        case .starRail: String(localized: .ledgerSectionStarRail)
        case .zzz: String(localized: .ledgerSectionZzz)
        default: String(localized: .ledgerSectionDefault)
        }
    }

    public static func ledgerMonthLabel(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count == 6, let month = Int(trimmed.suffix(2)) {
            let year = String(trimmed.prefix(4))
            return String(localized: .ledgerMonthYearMonth(year, month))
        }
        if let month = Int(trimmed), (1...12).contains(month) {
            return String(localized: .ledgerMonthNumber(month))
        }
        return trimmed.isEmpty ? String(localized: .ledgerMonthCurrent) : trimmed
    }

    public static func ledgerMonthOverMonth(_ badge: LedgerMonthSummary.MonthOverMonthBadge) -> String {
        String(localized: .ledgerMonthOverMonth(badge.deltaText))
    }

    public static func notePrimaryResourceName(for game: GameID) -> String {
        switch game {
        case .genshin: String(localized: .noteResourceGenshin)
        case .starRail: String(localized: .noteResourceStarRail)
        case .zzz: String(localized: .noteResourceZzz)
        default: String(localized: .noteResourceDefault)
        }
    }

    public static func noteRemainingShort(for snapshot: GameNoteSnapshot, at now: Date = Date()) -> String {
        let secs = snapshot.remainingSeconds(at: now)
        guard secs > 0, snapshot.projectedPrimaryValue(at: now) < snapshot.maxPrimaryValue else {
            return String(localized: .noteRecoveryFull)
        }
        let totalMinutes = max(1, (secs + 59) / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        return "\(minutes)m"
    }

    public static func noteFullClock(
        for snapshot: GameNoteSnapshot,
        at now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        guard !snapshot.isFull(at: now) else {
            return String(localized: .noteRecoveryFull)
        }
        let target = snapshot.fullRecoveryDate
        let comps = calendar.dateComponents([.month, .day, .hour, .minute], from: target)
        let clock = String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
        if calendar.isDate(target, inSameDayAs: now) {
            return String(localized: .noteRecoveryFullToday(clock))
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
            calendar.isDate(target, inSameDayAs: tomorrow)
        {
            return String(localized: .noteRecoveryFullTomorrow(clock))
        }
        let dateClock = "\(comps.month ?? 1)/\(comps.day ?? 1) \(clock)"
        return String(localized: .noteRecoveryFullDate(dateClock))
    }

    // MARK: - 跨模块角色与档案展示名（集中处理空昵称、OS 端 nickname == uid 去重与区服回退）

    public static func primaryRoleTitle(
        for profile: GachaProfile?,
        role: GameRole?,
        sessions: [AccountSession],
        game: GameID
    ) -> String {
        let uid = role?.uid ?? profile?.uid ?? ""
        if let name = validRoleNickname(role?.nickname, uid: uid) {
            return name
        }
        if let name = validRoleNickname(profile?.nickname, uid: uid) {
            return name
        }
        let accountID = role?.accountID ?? profile?.accountID
        if let alias = trimmedNonEmpty(accountID.flatMap { id in sessions.first { $0.id == id }?.customAlias }) {
            return alias
        }
        return gameName(game)
    }

    public static func roleSwitcherItem(
        profile: GachaProfile,
        role: GameRole?,
        session: AccountSession?
    ) -> RoleSwitcherItem {
        let uid = profile.uid
        let nickname = validRoleNickname(role?.nickname, uid: uid) ?? validRoleNickname(profile.nickname, uid: uid)
        let alias = trimmedNonEmpty(session?.customAlias)
        let regionLabel = resolvedServerLabel(role: role, regionCode: profile.regionCode)

        let title: String
        var subtitleParts: [String] = []

        if let nickname {
            title = nickname
            if let alias, alias != nickname {
                subtitleParts.append(alias)
            }
        } else if let alias {
            title = alias
        } else {
            title = "UID \(uid)"
        }

        if let regionLabel, !subtitleParts.contains(regionLabel) {
            subtitleParts.append(regionLabel)
        }
        if title != "UID \(uid)" {
            subtitleParts.append(uid)
        }

        let subtitle = subtitleParts.isEmpty ? uid : subtitleParts.joined(separator: " · ")
        return RoleSwitcherItem(title: title, subtitle: subtitle)
    }

    /// 供实时便笺卡片与小组件配置页使用的角色身份副标题（优先角色昵称，同游戏多角色时附账号别名去歧义）。
    public static func roleIdentitySubtitle(
        for role: GameRole,
        session: AccountSession?,
        sameGameCount: Int
    ) -> String {
        let nickname = validRoleNickname(role.nickname, uid: role.uid)
        let alias = trimmedNonEmpty(session?.customAlias)

        if let nickname {
            if sameGameCount > 1, let alias, alias != nickname {
                return "\(nickname) · \(alias)"
            }
            return nickname
        }
        if let alias {
            return alias
        }
        if let displayName = trimmedNonEmpty(session?.effectiveDisplayName) {
            return displayName
        }
        return role.uid
    }

    public static func serverName(for regionCode: String) -> String? {
        switch regionCode {
        case "cn_gf01": return String(localized: .serverGenshinCelestia)
        case "cn_qd01": return String(localized: .serverGenshinIrminsul)
        case "prod_gf_cn": return String(localized: .serverOfficial)
        case "prod_qd_cn": return String(localized: .serverBilibili)
        case "os_asia", "prod_official_asia", "prod_gf_jp": return "Asia"
        case "os_usa", "prod_official_usa", "prod_gf_us": return "America"
        case "os_euro", "prod_official_eur", "prod_gf_eu": return "Europe"
        case "os_cht", "prod_official_cht", "prod_gf_sg": return "TW/HK/MO"
        default: return nil
        }
    }

    private static func validRoleNickname(_ raw: String?, uid: String) -> String? {
        guard let trimmed = trimmedNonEmpty(raw), trimmed != uid else {
            return nil
        }
        return trimmed
    }

    private static func trimmedNonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func resolvedServerLabel(role: GameRole?, regionCode: String) -> String? {
        if let roleName = trimmedNonEmpty(role?.regionName) {
            return roleName
        }
        if let role {
            return regionName(role.accountRegion)
        }
        return serverName(for: regionCode)
    }
}
