import SwiftUI

struct SplashView: View {
    @State private var appeared = false

    var body: some View {
        ZStack {
            Color(hex: "#0C0A0A")
                .ignoresSafeArea()

            // Warm Japanese lantern glow behind Torii + Moon
            RadialGradient(
                colors: [
                    KuraPalette.moonGold.opacity(0.22),
                    KuraPalette.toriiRed.opacity(0.14),
                    Color.clear
                ],
                center: .center,
                startRadius: 20,
                endRadius: 240
            )
            .ignoresSafeArea()
            .scaleEffect(appeared ? 1.05 : 0.85)
            .opacity(appeared ? 1 : 0)

            VStack(spacing: 18) {
                KuraToriiMoonEmblem(size: 112)
                    .scaleEffect(appeared ? 1.0 : 0.84)
                    .opacity(appeared ? 1.0 : 0.0)

                VStack(spacing: 6) {
                    Text("蔵 · KURA")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .tracking(4)
                        .foregroundStyle(Color(hex: "#F5F0E8"))
                    Text("PERSONAL TREASURY")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(3)
                        .foregroundStyle(KuraPalette.moonGold.opacity(0.8))
                }
                .opacity(appeared ? 1.0 : 0.0)
                .offset(y: appeared ? 0 : 10)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.48)) {
                appeared = true
            }
        }
    }
}
