import Foundation
import MiraDomain
import MiraUI

public nonisolated enum CNMissionsDegradationReason: String, Sendable, Hashable {
    case requiresFullAuth
    case unsupportedRegion

    public var localizedMessage: String {
        switch self {
        case .requiresFullAuth:
            String(localized: .missionsUnavailableAuth)
        case .unsupportedRegion:
            String(localized: .missionsUnavailableRegion)
        }
    }
}

public nonisolated enum CNMissionsAvailabilityEvaluator {
    public static func evaluate(
        session: AccountSession
    ) -> FeatureAvailability<CNMissionsDegradationReason> {
        guard session.region == .cn else {
            return .unavailable(reason: .unsupportedRegion, canUpgradeByQR: false)
        }
        if session.credentialTier == .fullSToken {
            return .available
        }
        return .unavailable(reason: .requiresFullAuth, canUpgradeByQR: true)
    }
}
