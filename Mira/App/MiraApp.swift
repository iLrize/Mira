import AppIntents
import FeatureCheckin
import MiraDomain
import SwiftUI
import UserNotifications

/// 向系统快捷指令与 Siri 注册每日签到捷径。
struct MiraShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: DailyCheckinIntent(),
            phrases: [
                "用 \(.applicationName) 执行每日签到",
                "\(.applicationName) 全部签到",
                "Run daily check-in with \(.applicationName)",
                "Check in all games with \(.applicationName)",
            ],
            shortTitle: "shortcuts.daily.checkin.title",
            systemImageName: "checkmark.circle"
        )
    }
}

/// 接管前台通知横幅展示与点击路由。
private final class MiraNotificationCenterDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private let onRouteRequested: @MainActor (MiraDeepLink.Route) -> Void

    init(onRouteRequested: @escaping @MainActor (MiraDeepLink.Route) -> Void) {
        self.onRouteRequested = onRouteRequested
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        if let gameRaw = info[StaminaNotificationConstants.targetGameKey] as? String,
            let game = GameID(rawValue: gameRaw)
        {
            let uid = info[StaminaNotificationConstants.targetUIDKey] as? String
            onRouteRequested(.notes(game: game, uid: uid))
            return
        }
        let targetTab = info[CheckinNotificationConstants.targetTabKey] as? String
        if targetTab == CheckinNotificationConstants.targetTabTodayValue {
            onRouteRequested(.today)
        }
    }
}

@main
struct MiraApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var dependencies: AppDependencies
    private let notificationDelegate: MiraNotificationCenterDelegate

    init() {
        // 须在 init() 同步注册，确保后台 Intent 冷启动时 @Dependency 命中真实容器。
        let deps = AppDependencies()
        AppDependencyManager.shared.add(dependency: deps.checkinIntentDependencies)
        self._dependencies = State(initialValue: deps)

        let delegate = MiraNotificationCenterDelegate { route in
            deps.handleNotificationRoute(route)
        }
        self.notificationDelegate = delegate
        UNUserNotificationCenter.current().delegate = delegate
    }

    var body: some Scene {
        WindowGroup {
            RootNavigationView(dependencies: dependencies)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task {
                    await dependencies.handleReturnToForeground()
                }
            }
        }
    }
}
