import SwiftUI

@main
struct KuraApp: App {
    @StateObject private var store = KuraStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
                .preferredColorScheme(store.preferredColorScheme)
                .task {
                    await store.initialSyncIfConfigured()
                }
        }
    }
}
