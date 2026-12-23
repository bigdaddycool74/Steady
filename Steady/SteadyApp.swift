import SwiftUI

@main
struct SteadyApp: App {
    @StateObject private var store = SteadyStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(store)
                .preferredColorScheme(store.appearanceMode.preferredColorScheme)
                .tint(store.accentTheme.primary)
                .task {
                    await store.initialLoad()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .active:
                        store.refreshWidgetDiagnostics()
                        Task {
                            await store.refreshHealthData(requestAuthorizationIfNeeded: false)
                        }
                    case .background, .inactive:
                        store.syncWidgetSnapshot()
                    @unknown default:
                        break
                    }
                }
        }
    }
}
