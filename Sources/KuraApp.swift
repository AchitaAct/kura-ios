import SwiftUI

@main
struct KuraApp: App {
    @StateObject private var store = KuraStore()
    @ObservedObject private var deepLink = KuraDeepLinkCenter.shared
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
            .font(store.appFont(size: 15, weight: .regular))
            .tint(store.accentColor)
            .onAppear {
                KuraWindowKeyboardDismissController.shared.installIfNeeded()
                if deepLink.shouldSkipSplash {
                    showSplash = false
                    deepLink.shouldSkipSplash = false
                }
            }
            .onChange(of: deepLink.shouldSkipSplash) { _, skip in
                if skip {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showSplash = false
                    }
                    deepLink.shouldSkipSplash = false
                }
            }
        }
    }
}
