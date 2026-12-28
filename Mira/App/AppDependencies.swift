import FeatureAccounts
import FeatureCheckin
import FeatureGacha
import FeatureLedger
import FeatureNotes
import Foundation
import MiraDemo
import MiraDomain
import MiraNetwork
import MiraStorage
import MiraUI
import Observation

#if MIRA_DIRECT_AUTH
    import MiraAuthDirect
#endif

/// 单一运行环境（生产或演示）的依赖容器快照；切换演示模式时热替换本实例，Feature 层无 `isDemoMode` 分支。
@MainActor
struct AppContainer {
    let isDemo: Bool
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

/// 进程级 Composition Root：在 `MiraApp.init()` 同步构造以服务前台 UI 与后台 `AppIntents`；容器异常时降级内存库并暴露 `startupError`。
@MainActor
@Observable
final class AppDependencies {
    private static let demoModeDefaultsKey = "mira.isDemoMode"

    let realContainer: AppContainer
    let demoContainer: AppContainer
    let realCoordinator: WorkspaceCoordinator
    let demoCoordinator: WorkspaceCoordinator
    let captchaPresenter: CaptchaModalPresenter
    let webFallbackVerifier: WebViewFallbackVerifier
    #if MIRA_DIRECT_AUTH
        let directAuthPlugin: DirectAuthPlugin
    #endif
    let keychainStore: SharedKeychainStore
    let checkinIntentDependencies: CheckinIntentDependencies
    let startupError: MiraError?

    var isDemoMode: Bool {
        didSet {
            UserDefaults.standard.set(isDemoMode, forKey: Self.demoModeDefaultsKey)
        }
    }

    private var lastForegroundRefreshAt: Date?

    var activeCoordinator: WorkspaceCoordinator {
        isDemoMode ? demoCoordinator : realCoordinator
    }

    init() {
        let savedDemoMode = UserDefaults.standard.bool(forKey: Self.demoModeDefaultsKey)
        self.isDemoMode = savedDemoMode

        let captchaPresenter = CaptchaModalPresenter()
        let webFallbackVerifier = WebViewFallbackVerifier()
        self.captchaPresenter = captchaPresenter
        self.webFallbackVerifier = webFallbackVerifier

        let configProvider = BundledProtocolConfig()
        let accessGroup = SecKeychainBackend.resolveAccessGroup()
        let keychainBackend = SecKeychainBackend(accessGroup: accessGroup)
        let keychainStore = SharedKeychainStore(backend: keychainBackend, syncPolicy: .localOnly)
        self.keychainStore = keychainStore

        // 容器权限异常时回退内存库并记录 startupError，避免冷启动崩溃。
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
        let ledgerAPI = LedgerAPI(pipeline: pipeline)
        let noteSnapshotCache = FileNoteSnapshotCache.shared
        let preferencesStore = AppGroupPreferencesStore.shared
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
            isDemo: false,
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

        // 演示容器全量绑定内存实现，隔离网络、磁盘与 Keychain。
        let demoEnv = DemoEnvironment()
        let demoNoteCache = InMemoryNoteSnapshotCache()
        let demoPreferences = InMemoryPreferencesStore()
        let demoAccountService = AccountService(
            sessionStore: demoEnv,
            templateStore: demoEnv,
            roleStore: demoEnv,
            checkinLogStore: demoEnv,
            gachaLinker: demoEnv,
            bindingService: demoEnv,
            deviceFPService: nil,
            refreshCoordinator: nil,
            noteSnapshotCache: demoNoteCache
        )
        let demoCheckinRunner = CheckinQueueRunner(
            sessionStore: demoEnv,
            roleStore: demoEnv,
            checkinService: demoEnv,
            cnMissionsService: demoEnv,
            logStore: demoEnv,
            preferencesStore: demoPreferences
        )
        let demoGachaSyncService = GachaSyncService(
            genshinStore: demoEnv,
            starRailStore: demoEnv,
            zzzStore: demoEnv
        )
        let demoGachaArchiveService = GachaArchiveService(
            genshinStore: demoEnv,
            starRailStore: demoEnv,
            zzzStore: demoEnv
        )
        self.demoContainer = AppContainer(
            isDemo: true,
            buildVariantName: buildVariantName,
            configProvider: configProvider,
            sessionStore: demoEnv,
            roleStore: demoEnv,
            noteSnapshotCache: demoNoteCache,
            preferencesStore: demoPreferences,
            ledgerService: DemoLedgerService(),
            notesService: DemoNotesService(),
            checkinQueueRunner: demoCheckinRunner,
            gachaSyncService: demoGachaSyncService,
            gachaArchiveService: demoGachaArchiveService,
            accountService: demoAccountService,
            accountAuthService: sharedAuthService,
            refreshCoordinator: nil,
            extraAuthFlows: extraFlows
        )

        // 后台 Intent 始终绑定真实容器，并在执行前失效进程内 Keychain 缓存。
        self.checkinIntentDependencies = CheckinIntentDependencies(
            queueRunner: realCheckinRunner,
            preferencesStore: preferencesStore,
            invalidateSessionCache: { [keychainStore] in
                await keychainStore.invalidateCache()
            }
        )

        self.realCoordinator = WorkspaceCoordinator(container: self.realContainer)
        self.demoCoordinator = WorkspaceCoordinator(container: self.demoContainer)
    }

    func handleNotificationRoute(_ route: MiraDeepLink.Route) {
        activeCoordinator.openRoute(route)
    }

    /// 前台激活节流刷新（60s）：失效 Keychain 缓存并对 `fullSToken` 账号执行静默预换票。
    func handleReturnToForeground() async {
        guard !isDemoMode else {
            return
        }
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
        // 同步另一 Target / 快捷指令 / 小组件在后台期间产生的账号、签到与便笺变更。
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
