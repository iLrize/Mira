import Foundation
import MiraDomain
import MiraUI
import SwiftUI

struct GachaProfileContextCard: View {
    let game: GameID
    let displayTitle: String
    let currentProfile: GachaProfile?
    let currentRole: GameRole?
    let profiles: [GachaProfile]
    let switcherItemForProfile: (GachaProfile) -> RoleSwitcherItem
    let onSelectUID: (String) -> Void

    var body: some View {
        let accent = MiraSemanticColor.gameAccent(for: game)

        SurfaceCard(padding: MiraSpacing.small) {
            HStack(spacing: MiraSpacing.small) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accent)
                    .frame(width: 3, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(displayTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let regionTag {
                            StatusBadge(regionTag, tone: currentRole?.accountRegion == .cn ? .accent : .neutral)
                        }
                    }

                    HStack(spacing: 8) {
                        if let uid = currentProfile?.uid {
                            Text(verbatim: "UID \(uid)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .miraMonospacedMetric()
                        } else {
                            Text(.gachaProfileEmpty)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let lastSynced = currentProfile?.lastSyncedAt {
                            Text(
                                verbatim:
                                    "· \(String(localized: .gachaSyncedAt(Self.syncDateFormatter.string(from: lastSynced))))"
                            )
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .miraMonospacedMetric()
                        }
                    }
                }

                Spacer(minLength: 4)

                if profiles.count > 1 {
                    Menu {
                        ForEach(profiles, id: \.uid) { profile in
                            let display = switcherItemForProfile(profile)
                            Toggle(
                                isOn: Binding(
                                    get: { profile.uid == currentProfile?.uid },
                                    set: { isOn in
                                        guard isOn, profile.uid != currentProfile?.uid else { return }
                                        onSelectUID(profile.uid)
                                    }
                                )
                            ) {
                                Text(display.title)
                                Text(display.subtitle)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(.commonSwitch)
                                .font(.caption.weight(.medium))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(MiraSurface.elevated, in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var regionTag: String? {
        if let role = currentRole {
            return role.regionName.isEmpty
                ? DomainDisplayFormatter.regionName(role.accountRegion)
                : role.regionName
        }
        if let code = currentProfile?.regionCode, !code.isEmpty {
            return code
        }
        return nil
    }

    private static let syncDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()
}
