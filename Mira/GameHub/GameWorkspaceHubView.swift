import FeatureGacha
import FeatureLedger
import FeatureNotes
import MiraDomain
import MiraUI
import SwiftUI

/// 「游戏」Tab 概览面板，状态切换与刷新委托给 `WorkspaceCoordinator`。
struct GameWorkspaceHubView: View {
    @Bindable var coordinator: WorkspaceCoordinator

    @Namespace private var switcherNamespace

    var body: some View {
        let selectedGame = coordinator.selectedGame
        let sections = GameManifest.availableSections(for: selectedGame)

        NavigationStack(path: $coordinator.gameHubPath) {
            VStack(spacing: 0) {
                gameSwitcherStrip(selectedGame: selectedGame)

                ScrollView {
                    LazyVStack(spacing: MiraSpacing.medium) {
                        activeIdentityCard(selectedGame: selectedGame)

                        ForEach(sections) { section in
                            sectionCard(section: section, game: selectedGame)
                        }
                    }
                    .padding(MiraSpacing.medium)
                }
            }
            .background(MiraSurface.canvas)
            .miraCompactTabTitle(String(localized: .tabGames))
            .navigationDestination(for: GameSection.self) { section in
                switch section {
                case .notes:
                    NotesDetailView(viewModel: coordinator.notesViewModel)
                case .gacha:
                    GachaWorkspaceView(
                        viewModel: coordinator.gachaViewModel,
                        embedsNavigationStack: false
                    ) { nextUID in
                        Task {
                            await coordinator.selectContext(game: coordinator.selectedGame, uid: nextUID)
                        }
                    }
                case .ledger:
                    LedgerDetailView(viewModel: coordinator.ledgerViewModel)
                }
            }
            .refreshable {
                await coordinator.refreshGameHub()
            }
            .task {
                await coordinator.bootstrap()
            }
        }
    }

    @ViewBuilder
    private func sectionCard(section: GameSection, game: GameID) -> some View {
        switch section {
        case .notes:
            let notesVM = coordinator.notesViewModel
            let hasRole = coordinator.activeRole != nil
            if hasRole {
                NavigationLink(value: GameSection.notes) {
                    NotesHubSummaryCard(
                        game: game,
                        snapshot: notesVM.activeSnapshot,
                        hasBoundRole: true,
                        isLoading: notesVM.isLoadingActive,
                        errorPresentation: notesVM.activeError,
                        onRetry: { Task { await notesVM.refreshActive() } }
                    )
                }
                .buttonStyle(.plain)
            } else {
                NotesHubSummaryCard(
                    game: game,
                    snapshot: nil,
                    hasBoundRole: false,
                    isLoading: false,
                    errorPresentation: nil,
                    onRetry: {}
                )
            }

        case .gacha:
            NavigationLink(value: GameSection.gacha) {
                GachaHubSummaryCard(
                    game: game,
                    digest: coordinator.gachaViewModel.hubDigest
                )
            }
            .buttonStyle(.plain)

        case .ledger:
            let ledgerVM = coordinator.ledgerViewModel
            if case .available = ledgerVM.availability {
                NavigationLink(value: GameSection.ledger) {
                    LedgerHubSummaryCard(
                        game: game,
                        availability: ledgerVM.availability,
                        summary: ledgerVM.summary,
                        isLoading: ledgerVM.isLoadingSummary,
                        errorPresentation: ledgerVM.errorPresentation,
                        onRetry: { Task { await ledgerVM.refreshCurrentMonth() } }
                    )
                }
                .buttonStyle(.plain)
            } else {
                LedgerHubSummaryCard(
                    game: game,
                    availability: ledgerVM.availability,
                    summary: nil,
                    isLoading: false,
                    errorPresentation: nil,
                    onRetry: {}
                )
            }
        }
    }

    /// 顶栏游戏切换条：≤ 4 款等分铺满，超过 4 款横向滚动。
    @ViewBuilder
    private func gameSwitcherStrip(selectedGame: GameID) -> some View {
        let games = GameManifest.gamesWithWorkspaceSections
        VStack(spacing: 0) {
            if games.count <= 4 {
                HStack(spacing: 0) {
                    ForEach(games) { game in
                        gameSwitchTab(game: game, selectedGame: selectedGame, expandsEqually: true)
                    }
                }
                .padding(.horizontal, MiraSpacing.small)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: MiraSpacing.medium) {
                        ForEach(games) { game in
                            gameSwitchTab(game: game, selectedGame: selectedGame, expandsEqually: false)
                        }
                    }
                    .padding(.horizontal, MiraSpacing.medium)
                }
            }
            Divider().overlay(MiraSurface.hairline)
        }
        .background(MiraSurface.canvas)
    }

    private func gameSwitchTab(game: GameID, selectedGame: GameID, expandsEqually: Bool) -> some View {
        let isSelected = game == selectedGame
        let accent = MiraSemanticColor.gameAccent(for: game)

        return Button {
            guard game != selectedGame else { return }
            withAnimation(.snappy(duration: 0.22)) {
                coordinator.selectedGame = game
            }
            Task {
                await coordinator.selectContext(game: game, uid: nil)
            }
        } label: {
            VStack(spacing: 6) {
                Text(DomainDisplayFormatter.compactGameName(game))
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                ZStack {
                    Color.clear.frame(height: 2.5)
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(accent)
                            .frame(width: 24, height: 2.5)
                            .matchedGeometryEffect(id: "hub_game_tab", in: switcherNamespace)
                    }
                }
            }
            .frame(maxWidth: expandsEqually ? .infinity : nil)
            .padding(.top, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func activeIdentityCard(selectedGame: GameID) -> some View {
        let accent = MiraSemanticColor.gameAccent(for: selectedGame)
        let profile = coordinator.activeProfile
        let role = coordinator.activeRole
        let profiles = coordinator.profilesForSelectedGame

        return SurfaceCard(padding: MiraSpacing.small) {
            HStack(spacing: MiraSpacing.small) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accent)
                    .frame(width: 3, height: 34)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(coordinator.primaryDisplayTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let role {
                            let label =
                                role.regionName.isEmpty
                                ? DomainDisplayFormatter.regionName(role.accountRegion)
                                : role.regionName
                            StatusBadge(label, tone: role.accountRegion == .cn ? .accent : .neutral)
                        }
                    }

                    if let uid = profile?.uid {
                        Text(verbatim: "UID \(uid)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .miraMonospacedMetric()
                    } else {
                        Text(.hubNoBoundRole)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 4)

                if profiles.count > 1 {
                    Menu {
                        ForEach(profiles, id: \.uid) { item in
                            let display = coordinator.switcherItem(for: item)
                            Toggle(
                                isOn: Binding(
                                    get: { item.uid == profile?.uid },
                                    set: { isOn in
                                        guard isOn, item.uid != profile?.uid else { return }
                                        Task {
                                            await coordinator.selectContext(game: selectedGame, uid: item.uid)
                                        }
                                    }
                                )
                            ) {
                                Text(display.title)
                                Text(display.subtitle)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(.hubSwitchRole)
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
}
