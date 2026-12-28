import FeatureAccounts
import FeatureCheckin
import FeatureGacha
import FeatureLedger
import FeatureNotes
import Foundation
import MiraDomain
import MiraNetwork
import MiraStorage
import MiraUI
import Observation

#if MIRA_DIRECT_AUTH
    import MiraAuthDirect
#endif

/// 应用运行环境的完整依赖装配快照。
@MainActor
struct AppContainer {
    let buildVariantName: String
    let configProvider: any ProtocolConfigProviding
    let sessionStore: any SessionStoring
    let roleStore: any RoleCacheStoring
    let noteSnapshotCache: any NoteSnapshotCaching
    let preferencesStore: any AppPreferencesStoring
    let ledgerService: any LedgerServing
    let notesService: any NotesServing
    let checkinQueueRunner: CheckinQueueRunner
    let gachaSyncService: GachaSyncService
    let gachaArchiveService: GachaArchiveService
    let accountService: AccountService
    let accountAuthService: AccountAuthService
    let refreshCoordinator: SessionRefreshCoordinator?
    let extraAuthFlows: [any AuthFlowPresenting]
}

/// 进程级 Composition Root：在 `MiraApp.init()` 阶段同步构造，底层容器异常时降级为内存库而不崩溃。
@MainActor
@Observable
final class AppDependencies {
    let realContainer: AppContainer
    let realCoordinator: WorkspaceCoordinator
    let captchaPresenter: CaptchaModalPresenter
    let webFallbackVerifier: WebViewFallbackVerifier
    #if MIRA_DIRECT_AUTH
        let directAuthPlugin: DirectAuthPlugin
    #endif
    let keychainStore: SharedKeychainStore
    let checkinIntentDependencies: CheckinIntentDependencies
    let startupError: MiraError?

    private var lastForegroundRefreshAt: Date?

    var activeCoordinator: WorkspaceCoordinator { realCoordinator }

    init() {
        let captchaPresenter = CaptchaModalPresenter()
        self.captchaPresenter = captchaPresenter
        let webFallbackVerifier = WebViewFallbackVerifier()
        self.webFallbackVerifier = webFallbackVerifier

        let configProvider = BundledProtocolConfig()
        let accessGroup = SecKeychainBackend.resolveAccessGroup()
        let keychainBackend = SecKeychainBackend(accessGroup: accessGroup)
        let keychainStore = SharedKeychainStore(backend: keychainBackend, syncPolicy: .localOnly)
        self.keychainStore = keychainStore

        // 优先打开 App Group 共享库；若容器权限异常则记录诊断错误并回退至只读安全态，绝不 fatalError。
        let database: MiraDatabase
        let capturedStartupError: MiraError?
        do {
            database = try MiraDatabase.openShared()
            capturedStartupError = nil
        } catch let error as MiraError {
            MiraLog.storage.fault(
                "Falling back to in-memory database after startup error: \(error.diagnosticCode, privacy: .public)"
            )
            capturedStartupError = error
            database = Self.makeFallbackDatabase()
        } catch {
            let wrapped = MiraError.storageUnavailable(detail: error.localizedDescription)
            capturedStartupError = wrapped
            database = Self.makeFallbackDatabase()
        }
        self.startupError = capturedStartupError

        let httpClient = URLSessionHTTPClient()
        let executor = CoreTransportExecutor(
            transport: httpClient,
            sessionStore: keychainStore,
            configProvider: configProvider,
            captchaSolver: captchaPresenter
        )
        let refreshCoordinator = SessionRefreshCoordinator(
            sessionStore: keychainStore,
            executor: executor
        )
        let pipeline = RequestPipeline(
            executor: executor,
            refreshCoordinator: refreshCoordinator,
            sessionStore: keychainStore
        )

        let deviceFPService = DeviceFPService(transport: httpClient)
        let porteAPI = PorteSessionAPI(pipeline: pipeline)
        let bindingAPI = BindingAPI(pipeline: pipeline, sessionStore: keychainStore)
        let checkinAPI = CheckinAPI(
            pipeline: pipeline,
            configProvider: configProvider,
            captchaSolver: captchaPresenter
        )
        let cnMissionsAPI = CNMissionsAPI(pipeline: pipeline)
        let preferencesStore = AppGroupPreferencesStore.shared
        let ledgerAPI = LedgerAPI(pipeline: pipeline)
        let noteSnapshotCache = FileNoteSnapshotCache.shared
        let notesAPI = NotesAPI(pipeline: pipeline, snapshotCache: noteSnapshotCache)
        let gachaAuthAPI = GachaAuthAPI(pipeline: pipeline, sessionStore: keychainStore)
        let genshinGachaAPI = GenshinGachaAPI(pipeline: pipeline)
        let starRailGachaAPI = StarRailGachaAPI(pipeline: pipeline)
        let zzzGachaAPI = ZZZGachaAPI(pipeline: pipeline)

        let roleStore = GRDBRoleCacheStore(database: database)
        let checkinLogStore = GRDBCheckinLogStore(database: database)
        let gachaLinker = GRDBGachaProfileLinker(database: database)
        let genshinStore = GRDBGenshinGachaStore(database: database)
        let starRailStore = GRDBStarRailGachaStore(database: database)
        let zzzStore = GRDBZZZGachaStore(database: database)

        let realAccountService = AccountService(
            sessionStore: keychainStore,
            templateStore: keychainStore,
            roleStore: roleStore,
            checkinLogStore: checkinLogStore,
            gachaLinker: gachaLinker,
            bindingService: bindingAPI,
            deviceFPService: deviceFPService,
            refreshCoordinator: refreshCoordinator,
            noteSnapshotCache: noteSnapshotCache
        )
        let sharedAuthService = AccountAuthService(porteAPI: porteAPI, deviceFPService: deviceFPService)
        let realCheckinRunner = CheckinQueueRunner(
            sessionStore: keychainStore,
            roleStore: roleStore,
            checkinService: checkinAPI,
            cnMissionsService: cnMissionsAPI,
            logStore: checkinLogStore,
            preferencesStore: preferencesStore
        )
        let realGachaSyncService = GachaSyncService(
            genshinStore: genshinStore,
            starRailStore: starRailStore,
            zzzStore: zzzStore,
            authAPI: gachaAuthAPI,
            genshinAPI: genshinGachaAPI,
            starRailAPI: starRailGachaAPI,
            zzzAPI: zzzGachaAPI
        )
        let realGachaArchiveService = GachaArchiveService(
            genshinStore: genshinStore,
            starRailStore: starRailStore,
            zzzStore: zzzStore
        )

        let buildVariantName: String
        let extraFlows: [any AuthFlowPresenting]
        #if MIRA_DIRECT_AUTH
            buildVariantName = "Mira Direct"
            let porteDirectAuthAPI = PorteDirectAuthAPI(pipeline: pipeline)
            let plugin = DirectAuthPlugin(
                directAuthAPI: porteDirectAuthAPI,
                deviceFPService: deviceFPService,
                captchaSolver: captchaPresenter,
                webFallback: webFallbackVerifier
            )
            self.directAuthPlugin = plugin
            extraFlows = plugin.authFlows
        #else
            buildVariantName = "Mira"
            extraFlows = []
        #endif

        self.realContainer = AppContainer(
            buildVariantName: buildVariantName,
            configProvider: configProvider,
            sessionStore: keychainStore,
            roleStore: roleStore,
            noteSnapshotCache: noteSnapshotCache,
            preferencesStore: preferencesStore,
            ledgerService: ledgerAPI,
            notesService: notesAPI,
            checkinQueueRunner: realCheckinRunner,
            gachaSyncService: realGachaSyncService,
            gachaArchiveService: realGachaArchiveService,
            accountService: realAccountService,
            accountAuthService: sharedAuthService,
            refreshCoordinator: refreshCoordinator,
            extraAuthFlows: extraFlows
        )

        self.checkinIntentDependencies = CheckinIntentDependencies(
            queueRunner: realCheckinRunner,
            preferencesStore: preferencesStore,
            invalidateSessionCache: { [keychainStore] in
                await keychainStore.invalidateCache()
            }
        )

        self.realCoordinator = WorkspaceCoordinator(container: self.realContainer)
    }

    func handleNotificationRoute(_ route: MiraDeepLink.Route) {
        activeCoordinator.openRoute(route)
    }

    /// 前台激活节流刷新（60s 内不重复）：失效跨进程 Keychain 缓存并对具备 `fullSToken` 的账号执行静默预换票。
    func handleReturnToForeground() async {
        let now = Date()
        if let last = lastForegroundRefreshAt, now.timeIntervalSince(last) < 60 {
            return
        }
        lastForegroundRefreshAt = now

        await keychainStore.invalidateCache()
        if let refreshCoordinator = realContainer.refreshCoordinator,
            let sessions = try? await keychainStore.allSessions()
        {
            for session in sessions where session.credentialTier == .fullSToken {
                await refreshCoordinator.preRefreshIfNeeded(for: session.id, now: now)
            }
        }
        await realCoordinator.refreshOnForeground()
    }

    private static func makeFallbackDatabase() -> MiraDatabase {
        do {
            return try MiraDatabase.inMemory()
        } catch {
            preconditionFailure("Unable to open fallback in-memory SQLite database: \(error)")
        }
    }
}
