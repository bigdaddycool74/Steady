import SwiftUI

@main
struct SteadyApp: App {
    @StateObject private var store = SteadyStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(store)
                .preferredColorScheme(store.appearanceMode.preferredColorScheme)
                .tint(store.accentTheme.primary)
                .task {
                    await store.initialLoad()
                }
        }
    }
}
