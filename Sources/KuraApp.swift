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
                    SplashView {
                        withAnimation(.easeOut(duration: 0.28)) {
                            showSplash = false
                        }
                    }
                    .environmentObject(store)
                    .transition(.opacity)
                    .zIndex(10)
                }
            }
            .preferredColorScheme(store.preferredColorScheme)
            .dynamicTypeSize(store.fontScaleLarge ? .large : .medium)
            .tint(store.accentColor)
        }
    }
}
