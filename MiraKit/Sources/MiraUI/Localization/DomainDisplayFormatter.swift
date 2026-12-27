import Foundation
import MiraDomain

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
}
