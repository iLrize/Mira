import Foundation
import MiraDomain
import MiraUI

public nonisolated enum LedgerAvailabilityReason: String, Sendable, Equatable, Hashable {
    case osRegionUnsupported
    case unsupportedGame
    case noBoundRole

    public var localizedMessage: String {
        switch self {
        case .osRegionUnsupported:
            String(localized: .ledgerUnavailableGlobal)
        case .unsupportedGame:
            String(localized: .ledgerUnavailableGame)
        case .noBoundRole:
            String(localized: .ledgerUnavailableUnlinked)
        }
    }
}

public nonisolated enum LedgerAvailabilityEvaluator {
    public static func evaluate(game: GameID, role: GameRole?) -> FeatureAvailability<LedgerAvailabilityReason> {
        guard GameManifest.availableSections(for: game).contains(.ledger) else {
            return .unavailable(reason: .unsupportedGame, canUpgradeByQR: false)
        }
        guard let role else {
            return .unavailable(reason: .noBoundRole, canUpgradeByQR: false)
        }
        guard GameManifest.supportsLedger(game: game, in: role.accountRegion) else {
            return .unavailable(reason: .osRegionUnsupported, canUpgradeByQR: false)
        }
        return .available
    }
}
