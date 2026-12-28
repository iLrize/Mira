import Foundation
import MiraDomain
import MiraUI
import SwiftUI

/// 实时便笺排序与显隐管理页，保存后同步至今日条、小组件与体力提醒。
struct TodayNotesManageSheet: View {
    let roles: [GameRole]
    let hiddenKeys: Set<String>
    let identitySubtitle: (GameRole) -> String
    let onSave: @MainActor ([String], Set<String>) async -> Void
    let onReset: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var orderedRoles: [GameRole]
    @State private var draftHiddenKeys: Set<String>

    init(
        roles: [GameRole],
        hiddenKeys: Set<String>,
        identitySubtitle: @escaping (GameRole) -> String,
        onSave: @escaping @MainActor ([String], Set<String>) async -> Void,
        onReset: @escaping @MainActor () async -> Void
    ) {
        self.roles = roles
        self.hiddenKeys = hiddenKeys
        self.identitySubtitle = identitySubtitle
        self.onSave = onSave
        self.onReset = onReset
        self._orderedRoles = State(initialValue: roles)
        self._draftHiddenKeys = State(initialValue: hiddenKeys)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(orderedRoles) { role in
                        let key = GameNoteSnapshot.cacheKey(game: role.game, uid: role.uid)
                        let isVisible = !draftHiddenKeys.contains(key)
                        HStack(spacing: MiraSpacing.small) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(MiraSemanticColor.gameAccent(for: role.game))
                                .frame(width: 3, height: 28)
                                .opacity(isVisible ? 1 : 0.35)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(DomainDisplayFormatter.compactGameName(role.game))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(isVisible ? .primary : .secondary)
                                Text(verbatim: "\(identitySubtitle(role)) · \(regionLabel(for: role))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Toggle(
                                isOn: Binding(
                                    get: { isVisible },
                                    set: { shown in
                                        if shown {
                                            draftHiddenKeys.remove(key)
                                        } else {
                                            draftHiddenKeys.insert(key)
                                        }
                                    }
                                )
                            ) {
                                EmptyView()
                            }
                            .labelsHidden()
                        }
                    }
                    .onMove { from, to in
                        orderedRoles.move(fromOffsets: from, toOffset: to)
                    }
                } footer: {
                    Text(.notesManageFooter)
                }

                Section {
                    Button(.notesManageReset) {
                        Task {
                            await onReset()
                            dismiss()
                        }
                    }
                }
            }
            #if os(iOS)
                .environment(\.editMode, .constant(.active))
            #endif
            .navigationTitle(.notesManageTitle)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(.commonCancel) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(.commonDone) {
                        let keys = orderedRoles.map { GameNoteSnapshot.cacheKey(game: $0.game, uid: $0.uid) }
                        let hidden = draftHiddenKeys
                        Task {
                            await onSave(keys, hidden)
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private func regionLabel(for role: GameRole) -> String {
        role.regionName.isEmpty ? DomainDisplayFormatter.regionName(role.accountRegion) : role.regionName
    }
}
