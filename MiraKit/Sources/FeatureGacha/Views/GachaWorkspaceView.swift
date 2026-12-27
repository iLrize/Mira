import Foundation
import MiraDomain
import MiraUI
import SwiftUI
import UniformTypeIdentifiers

/// 单游戏抽卡看板页，统一承载 UID 上下文、同步进度与 UIGF 导入导出。
public struct GachaWorkspaceView: View {
    @Bindable var viewModel: GachaWorkspaceViewModel
    let embedsNavigationStack: Bool
    let onUIDChanged: (@MainActor (String) -> Void)?

    @State private var exportDocument: UIGFExportDocument?
    @State private var showingExporter = false
    @State private var expandedEntryIDs: Set<String> = []

    public init(
        viewModel: GachaWorkspaceViewModel,
        embedsNavigationStack: Bool = false,
        onUIDChanged: (@MainActor (String) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.embedsNavigationStack = embedsNavigationStack
        self.onUIDChanged = onUIDChanged
    }

    public var body: some View {
        if embedsNavigationStack {
            NavigationStack {
                workspaceContent
            }
        } else {
            workspaceContent
        }
    }

    private var workspaceContent: some View {
        ScrollView {
            LazyVStack(spacing: MiraSpacing.medium) {
                GachaProfileContextCard(
                    game: viewModel.selectedGame,
                    displayTitle: viewModel.primaryDisplayTitle(
                        for: viewModel.currentProfile,
                        role: viewModel.associatedRoleForCurrentUID,
                        game: viewModel.selectedGame
                    ),
                    currentProfile: viewModel.currentProfile,
                    currentRole: viewModel.associatedRoleForCurrentUID,
                    profiles: viewModel.profilesForSelectedGame,
                    switcherItemForProfile: { profile in
                        viewModel.switcherItem(for: profile)
                    }
                ) { nextUID in
                    expandedEntryIDs.removeAll()
                    if let onUIDChanged {
                        onUIDChanged(nextUID)
                    } else {
                        Task { await viewModel.selectContext(game: viewModel.selectedGame, uid: nextUID) }
                    }
                }

                if viewModel.isSyncing {
                    FloatingStatusBanner(
                        text: syncProgressText,
                        systemImage: "arrow.triangle.2.circlepath"
                    ) {
                        Button(.commonCancel) {
                            viewModel.cancelSync()
                        }
                        .font(.caption.weight(.semibold))
                    }
                }

                if let notice = viewModel.importResultNotice {
                    SurfaceCard {
                        HStack {
                            Text(notice)
                                .font(.subheadline)
                            Spacer()
                            Button(.commonClose) {
                                viewModel.importResultNotice = nil
                            }
                            .font(.caption)
                        }
                    }
                }

                if let error = viewModel.errorPresentation {
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(error.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MiraSemanticColor.error)
                            Text(error.message)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                switch viewModel.selectedGame {
                case .genshin:
                    GenshinGachaDetailView(
                        selectedPool: $viewModel.genshinPool,
                        poolStripItems: viewModel.poolStripItems,
                        summary: viewModel.genshinSummary,
                        expandedEntryIDs: $expandedEntryIDs,
                        onPoolChanged: { await viewModel.ensureCurrentPoolAnalyzed() },
                        onRequestSync: { viewModel.showingSyncSheet = true },
                        onRequestImport: { viewModel.showingImporter = true }
                    )
                case .starRail:
                    StarRailGachaDetailView(
                        selectedPool: $viewModel.starRailPool,
                        poolStripItems: viewModel.poolStripItems,
                        summary: viewModel.starRailSummary,
                        expandedEntryIDs: $expandedEntryIDs,
                        onPoolChanged: { await viewModel.ensureCurrentPoolAnalyzed() },
                        onRequestSync: { viewModel.showingSyncSheet = true },
                        onRequestImport: { viewModel.showingImporter = true }
                    )
                case .zzz:
                    ZZZGachaDetailView(
                        selectedPool: $viewModel.zzzPool,
                        poolStripItems: viewModel.poolStripItems,
                        summary: viewModel.zzzSummary,
                        expandedEntryIDs: $expandedEntryIDs,
                        onPoolChanged: { await viewModel.ensureCurrentPoolAnalyzed() },
                        onRequestSync: { viewModel.showingSyncSheet = true },
                        onRequestImport: { viewModel.showingImporter = true }
                    )
                default:
                    GachaEmptyCardView(
                        onSync: { viewModel.showingSyncSheet = true },
                        onImport: { viewModel.showingImporter = true }
                    )
                }
            }
            .padding(MiraSpacing.medium)
        }
        .background(MiraSurface.canvas)
        .navigationTitle(navigationTitleText)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(.commonSync) {
                    viewModel.showingSyncSheet = true
                }
                .disabled(viewModel.isSyncing)

                Menu {
                    Button(.gachaMenuImport) {
                        viewModel.showingImporter = true
                    }
                    Button(.gachaMenuExport) {
                        Task {
                            if let data = try? await viewModel.exportUIGFv4Data() {
                                exportDocument = UIGFExportDocument(data: data)
                                showingExporter = true
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $viewModel.showingSyncSheet) {
            GachaSyncSheet(
                game: viewModel.selectedGame,
                session: viewModel.associatedSessionForCurrentUID,
                onDirectSync: {
                    viewModel.showingSyncSheet = false
                    viewModel.startDirectSync()
                },
                onURLSync: { rawURL in
                    viewModel.showingSyncSheet = false
                    viewModel.startSyncFromURL(rawURL)
                },
                onImportFile: {
                    viewModel.showingSyncSheet = false
                    viewModel.showingImporter = true
                }
            )
        }
        .fileImporter(isPresented: $viewModel.showingImporter, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    Task { await viewModel.importArchiveData(data) }
                }
            }
        }
        .fileExporter(
            isPresented: $showingExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "mira_gacha_uigf_v4.json"
        ) { _ in }
        .task {
            if viewModel.profiles.isEmpty {
                await viewModel.reload()
            } else {
                await viewModel.refreshAnalysis()
            }
        }
    }

    private var navigationTitleText: String {
        switch viewModel.selectedGame {
        case .genshin: String(localized: .gachaNavGenshin)
        case .starRail: String(localized: .gachaNavStarrail)
        case .zzz: String(localized: .gachaNavZzz)
        default: String(localized: .gachaSectionDefault)
        }
    }

    private var syncProgressText: String {
        if let progress = viewModel.syncProgress {
            return String(
                localized: .syncProgressDetail(
                    progress.poolCode, progress.page, progress.fetchedCount, progress.newlyAddedCount))
        }
        return String(localized: .syncProgressStarting)
    }
}
