import SwiftUI

@main
struct MiraApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var dependencies = AppDependencies()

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
