import Foundation
import MiraDomain
import MiraUI

public nonisolated enum GachaSyncDegradationReason: String, Sendable, Hashable {
    case cnWebCookieUnsupported
    case cnStarRailDirectUnsupported
    case accountUnavailable

    public var localizedMessage: String {
        switch self {
        case .cnWebCookieUnsupported:
            String(localized: .gachaSyncUnavailableAuth)
        case .cnStarRailDirectUnsupported:
            String(localized: .gachaSyncUnavailableGame)
        case .accountUnavailable:
            String(localized: .gachaSyncUnavailableAccount)
        }
    }
}

public nonisolated enum GachaSyncAvailabilityEvaluator {
    public static func evaluate(
        game: GameID,
        session: AccountSession?
    ) -> FeatureAvailability<GachaSyncDegradationReason> {
        guard let session else {
            return .unavailable(reason: .accountUnavailable, canUpgradeByQR: false)
        }
        switch (session.region, game) {
        // OS 全游戏在网页授权下可走 genAuthKeyByCookieToken，不依赖 stoken。
        case (.os, .genshin), (.os, .starRail), (.os, .zzz):
            return .available
        // CN 星铁 genAuthKey 实测恒返回 -100，无论是否持有 stoken 均需走链接或 UIGF 导入。
        case (.cn, .starRail):
            return .degraded(reason: .cnStarRailDirectUnsupported, canUpgradeByQR: false)
        case (.cn, .genshin), (.cn, .zzz):
            if session.credentialTier == .fullSToken {
                return .available
            }
            return .degraded(reason: .cnWebCookieUnsupported, canUpgradeByQR: true)
        default:
            return .unavailable(reason: .accountUnavailable, canUpgradeByQR: false)
        }
    }
}
