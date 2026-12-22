import SwiftUI

@main
struct KuraApp: App {
    @StateObject private var store = KuraStore()
    @State private var showSplash: Bool = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootTabView()
                    .environmentObject(store)

                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(10)
                }
            }
            .preferredColorScheme(store.preferredColorScheme)
            .task {
                async let syncTask: Void = store.initialSyncIfConfigured()
                try? await Task.sleep(nanoseconds: 750_000_000)
                withAnimation(.easeOut(duration: 0.38)) {
                    showSplash = false
                }
                _ = await syncTask
            }
        }
    }
}
