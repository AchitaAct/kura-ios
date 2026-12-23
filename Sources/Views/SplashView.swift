import SwiftUI
import UIKit

/// Authentic Kura Web v4 Hatsumode Hikido Shoji Manual-Open Launch Splash
/// with upgraded warm-golden lighting, real update check + Google Sheet sync during boot,
/// breathing "Tap to open door" CTA (no auto-open), tactile press preview, and
/// 3D inward door swing + Conan golden light blade + warm sanctuary flash reveal.
struct SplashView: View {
    @EnvironmentObject private var store: KuraStore
    let onFinished: () -> Void

    @State private var progress: CGFloat = 0.08
    @State private var statusText: String = ""
    @State private var isReady: Bool = false
    @State private var isPressing: Bool = false
    @State private var isOpening: Bool = false
    @State private var flashOpacity: Double = 0.0
    @State private var sceneOpacity: Double = 1.0
    @State private var hasTriggeredOpen: Bool = false

    @State private var lanternSway: Bool = false
    @State private var readyPulse: Bool = false
    @State private var ctaBreathe: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let doorAreaWidth = min(w * 0.78, 360)
            let singleDoorW = doorAreaWidth / 2.0
            let eavesHeight = max(84, geo.safeAreaInsets.top + 54)
            let sillHeight = max(124, geo.safeAreaInsets.bottom + 98)
            let wallHeight = max(240, h - eavesHeight - sillHeight)

            ZStack {
                // 0. Inner Sanctuary Golden Bloom (revealed as 3D doors swing open)
                sanctuaryInteriorGlow

                // 1. Main Hikido Temple Architecture Stage (zooms in slightly on open)
                ZStack {
                    // Twilight backdrop behind eaves & side margins
                    LinearGradient(
                        colors: [
                            Color(hex: "#0D111E"),
                            Color(hex: "#16141A"),
                            Color(hex: "#120D0A")
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()

                    // Subtle cool moonlight wash on upper-right vs warm lantern wash on upper-left
                    RadialGradient(
                        colors: [Color(hex: "#94B6E8").opacity(0.16), Color.clear],
                        center: UnitPoint(x: 0.88, y: 0.14),
                        startRadius: 10,
                        endRadius: w * 0.65
                    )
                    .ignoresSafeArea()

                    // Middle Wall Layer: Side Shoji Walls + Center Double Golden-Cedar Doors
                    VStack(spacing: 0) {
                        Spacer().frame(height: eavesHeight)

                        ZStack {
                            // Backlit Side Shoji Walls flanking the double doors
                            HStack(spacing: 0) {
                                sideShojiWall(isLeft: true)
                                Spacer().frame(width: doorAreaWidth)
                                sideShojiWall(isLeft: false)
                            }
                            .frame(width: w, height: wallHeight)

                            // Dark Recessed Doorway Frame
                            Rectangle()
                                .fill(Color.clear)
                                .frame(width: doorAreaWidth + 14, height: wallHeight)
                                .overlay(
                                    HStack {
                                        timberPost(width: 7)
                                        Spacer()
                                        timberPost(width: 7)
                                    }
                                )

                            // Center Double Golden-Cedar Doors (3D inward swing on open)
                            HStack(spacing: 0) {
                                hikidoCedarDoor(isLeft: true, width: singleDoorW, height: wallHeight)
                                    .rotation3DEffect(
                                        .degrees(isOpening ? 80 : (isPressing ? 9 : 0)),
                                        axis: (x: 0, y: 1, z: 0),
                                        anchor: .leading,
                                        perspective: 0.45
                                    )
                                    .offset(x: isOpening ? -16 : 0)

                                hikidoCedarDoor(isLeft: false, width: singleDoorW, height: wallHeight)
                                    .rotation3DEffect(
                                        .degrees(isOpening ? -80 : (isPressing ? -9 : 0)),
                                        axis: (x: 0, y: 1, z: 0),
                                        anchor: .trailing,
                                        perspective: 0.45
                                    )
                                    .offset(x: isOpening ? 16 : 0)
                            }
                            .frame(width: doorAreaWidth, height: wallHeight)
                            .clipped()

                            // Glowing Vertical Center Seam (pulses softly when ready, blazes on press/open)
                            centerSeamLight(height: wallHeight)
                        }
                        .frame(width: w, height: wallHeight)

                        // Bottom Dark Timber Sill + Stone Entrance Walkway
                        bottomWalkwayAndSill(width: w, height: sillHeight)
                    }
                    .ignoresSafeArea()

                    // Warm Lantern Ambient Spill across left eaves & upper-left door
                    RadialGradient(
                        colors: [
                            Color(hex: "#FFD078").opacity(0.28),
                            Color(hex: "#F28B38").opacity(0.11),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.16, y: 0.19),
                        startRadius: 8,
                        endRadius: w * 0.72
                    )
                    .allowsHitTesting(false)
                    .ignoresSafeArea()

                    // Ambient Floating Golden Lantern Motes & Subtle Winter Snow
                    ambientParticlesLayer
                        .allowsHitTesting(false)
                        .ignoresSafeArea()

                    // Top Dark Timber Eaves + Rafters + Shimenawa + Chochin Lantern + Ume Branch
                    VStack(spacing: 0) {
                        hikidoEavesAndDecor(width: w, eavesHeight: eavesHeight)
                        Spacer()
                    }
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
                }
                .scaleEffect(isOpening ? 1.18 : 1.0)
                .opacity(isOpening ? 0.15 : 1.0)

                // 2. Conan-Style Vertical Golden Light Blade (bursts when opening)
                if isOpening {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.clear,
                                    Color(hex: "#FFE39A").opacity(0.95),
                                    Color(hex: "#FFFDF5"),
                                    Color(hex: "#FFE39A").opacity(0.95),
                                    Color.clear
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: isOpening ? w * 0.55 : 4, height: h)
                        .blur(radius: 18)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }

                // 3. Frameless Bottom CTA (Progress Bar while booting -> Breathing "Tap to open door" when ready)
                VStack {
                    Spacer()
                    bottomCTAArea
                        .padding(.bottom, max(28, geo.safeAreaInsets.bottom + 18))
                }
                .opacity(isOpening ? 0 : 1)
                .allowsHitTesting(false)

                // 4. Warm Golden Sanctuary Flash Veil (smoothly transitions into RootTabView)
                Color(hex: "#FFF8E6")
                    .opacity(flashOpacity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            .opacity(sceneOpacity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard isReady, !hasTriggeredOpen else { return }
                        if !isPressing {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.easeOut(duration: 0.14)) {
                                isPressing = true
                            }
                        }
                    }
                    .onEnded { _ in
                        guard isReady, !hasTriggeredOpen else {
                            isPressing = false
                            return
                        }
                        triggerManualDoorOpen()
                    }
            )
        }
        .ignoresSafeArea()
        .onAppear {
            startAmbientLoops()
            Task {
                await runBootSequence()
            }
        }
    }

    // MARK: - Boot Sequence (Real Update Check + Google Sheet Sync)

    @MainActor
    private func runBootSequence() async {
        // Stage 1: Check SideStore source.json for newer version
        statusText = store.isThai ? "กำลังตรวจสอบอัปเดต..." : "Checking for updates..."
        withAnimation(.easeOut(duration: 0.35)) {
            progress = 0.28
        }
        await store.checkForSideStoreUpdate()

        // Stage 2: Sync with Google Sheet if configured
        if store.hasCloudSync {
            statusText = store.isThai ? "กำลังซิงก์ข้อมูล..." : "Syncing data..."
            withAnimation(.easeInOut(duration: 0.45)) {
                progress = 0.58
            }
            await store.pullFromGoogleSheet(timeout: 12)
            withAnimation(.easeOut(duration: 0.32)) {
                progress = 0.94
            }
        } else {
            statusText = store.isThai ? "กำลังเตรียมข้อมูล..." : "Preparing vault..."
            withAnimation(.easeInOut(duration: 0.38)) {
                progress = 0.92
            }
            try? await Task.sleep(nanoseconds: 340_000_000)
        }

        // Stage 3: Ready — wait for user to tap manually (NO auto-open)
        withAnimation(.easeOut(duration: 0.25)) {
            progress = 1.0
        }
        try? await Task.sleep(nanoseconds: 220_000_000)

        withAnimation(.easeInOut(duration: 0.45)) {
            isReady = true
        }
        withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
            readyPulse = true
        }
        withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
            ctaBreathe = true
        }
    }

    private func startAmbientLoops() {
        withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
            lanternSway = true
        }
    }

    private func triggerManualDoorOpen() {
        guard !hasTriggeredOpen else { return }
        hasTriggeredOpen = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        // 3D doors swing open smoothly (0.95s) + Conan-style vertical golden light blade
        withAnimation(.timingCurve(0.20, 0.82, 0.34, 1.0, duration: 0.95)) {
            isPressing = false
            isOpening = true
        }

        // Warm sanctuary golden flash blooms clearly (0.45s) as doors swing wide
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            withAnimation(.easeInOut(duration: 0.45)) {
                flashOpacity = 0.95
            }
        }

        // Gentle crossfade into the clean app canvas
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.88) {
            withAnimation(.easeOut(duration: 0.38)) {
                sceneOpacity = 0.0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.28) {
            onFinished()
        }
    }

    // MARK: - Inner Sanctuary Glow

    private var sanctuaryInteriorGlow: some View {
        ZStack {
            RadialGradient(
                colors: [
                    Color(hex: "#FFFDF2"),
                    Color(hex: "#FFE094"),
                    Color(hex: "#D97F34"),
                    Color(hex: "#2D1508")
                ],
                center: .center,
                startRadius: 12,
                endRadius: 420
            )
            .ignoresSafeArea()
            .opacity(isOpening ? 1.0 : (isReady ? 0.55 : 0.25))
        }
    }

    // MARK: - Side Backlit Shoji Walls

    private func sideShojiWall(isLeft: Bool) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "#F5E2BE"),
                    Color(hex: "#DFBC88"),
                    Color(hex: "#A87948")
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Warm interior candlelight spill
            RadialGradient(
                colors: [
                    Color(hex: "#FFF7DE").opacity(0.65),
                    Color(hex: "#F4C274").opacity(0.22),
                    Color.clear
                ],
                center: isLeft ? UnitPoint(x: 0.8, y: 0.42) : UnitPoint(x: 0.2, y: 0.42),
                startRadius: 4,
                endRadius: 140
            )

            // Delicate Shoji Lattice
            Canvas { ctx, sz in
                let barColor = Color(hex: "#3E2614").opacity(0.75)
                let rows = 8
                for r in 1..<rows {
                    let y = sz.height * CGFloat(r) / CGFloat(rows)
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: sz.width, y: y))
                    ctx.stroke(p, with: .color(barColor), lineWidth: 1.5)
                }
                let midX = sz.width * 0.5
                var vp = Path()
                vp.move(to: CGPoint(x: midX, y: 0))
                vp.addLine(to: CGPoint(x: midX, y: sz.height))
                ctx.stroke(vp, with: .color(barColor), lineWidth: 1.5)
            }

            // Soft vignette shadow toward outer edge
            LinearGradient(
                colors: [
                    Color.black.opacity(0.55),
                    Color.clear
                ],
                startPoint: isLeft ? .leading : .trailing,
                endPoint: isLeft ? .trailing : .leading
            )
        }
    }

    private func timberPost(width: CGFloat) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [Color(hex: "#2B190E"), Color(hex: "#160C06"), Color(hex: "#2B190E")],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: width)
    }

    // MARK: - Center Double Golden-Cedar Hikido Doors

    private func hikidoCedarDoor(isLeft: Bool, width: CGFloat, height: CGFloat) -> some View {
        let assetName = isLeft ? "splash_door_left" : "splash_door_right"
        return Group {
            if let customArt = UIImage(named: assetName) {
                Image(uiImage: customArt)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
            } else {
                proceduralCedarDoor(isLeft: isLeft, width: width, height: height)
            }
        }
    }

    private func proceduralCedarDoor(isLeft: Bool, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            // Rich Golden-Cedar Base Gradient (Polished from Kura Web v4)
            LinearGradient(
                colors: [
                    Color(hex: "#D6974B"),
                    Color(hex: "#AD6D2C"),
                    Color(hex: "#824D1D"),
                    Color(hex: "#4C290F")
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Warm top-left lantern highlight on cedar grain
            LinearGradient(
                colors: [
                    Color(hex: "#FFE1A0").opacity(isLeft ? 0.24 : 0.12),
                    Color.clear,
                    Color.black.opacity(0.28)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Vertical Cedar Wood Grain + Kumiko Joinery + Bottom Louvers
            Canvas { ctx, sz in
                // Subtle wood grain lines
                let grainCount = 14
                for i in 1..<grainCount {
                    let x = sz.width * CGFloat(i) / CGFloat(grainCount)
                    var gp = Path()
                    gp.move(to: CGPoint(x: x, y: 0))
                    gp.addLine(to: CGPoint(x: x, y: sz.height))
                    let alpha = (i % 3 == 0) ? 0.10 : 0.05
                    ctx.stroke(gp, with: .color(Color(hex: "#2A1407").opacity(alpha)), lineWidth: 1.0)
                }

                // Outer frame rails & stiles
                let frameInset: CGFloat = 10
                let frameRect = CGRect(x: frameInset, y: frameInset, width: sz.width - frameInset * 2, height: sz.height - frameInset * 2)
                ctx.stroke(Path(frameRect), with: .color(Color(hex: "#2E190B").opacity(0.85)), lineWidth: 5)
                ctx.stroke(Path(frameRect.insetBy(dx: 2.5, dy: 2.5)), with: .color(Color(hex: "#E8B670").opacity(0.22)), lineWidth: 1)

                // Upper Transom Kumiko Grid (top 26% with warm backlit washi feel)
                let transomBottom = sz.height * 0.28
                let transomRect = CGRect(x: frameInset + 4, y: frameInset + 4, width: sz.width - (frameInset + 4) * 2, height: transomBottom - frameInset - 6)
                ctx.fill(
                    Path(transomRect),
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: "#FCEBD0").opacity(0.26), Color(hex: "#E5AF65").opacity(0.14)]),
                        startPoint: CGPoint(x: 0, y: transomRect.minY),
                        endPoint: CGPoint(x: 0, y: transomRect.maxY)
                    )
                )
                for r in 1...2 {
                    let y = transomRect.minY + transomRect.height * CGFloat(r) / 3.0
                    var rp = Path()
                    rp.move(to: CGPoint(x: transomRect.minX, y: y))
                    rp.addLine(to: CGPoint(x: transomRect.maxX, y: y))
                    ctx.stroke(rp, with: .color(Color(hex: "#361E0E").opacity(0.8)), lineWidth: 2)
                }
                for c in 1...2 {
                    let x = transomRect.minX + transomRect.width * CGFloat(c) / 3.0
                    var cp = Path()
                    cp.move(to: CGPoint(x: x, y: transomRect.minY))
                    cp.addLine(to: CGPoint(x: x, y: transomRect.maxY))
                    ctx.stroke(cp, with: .color(Color(hex: "#361E0E").opacity(0.8)), lineWidth: 2)
                }

                // Horizontal Mid-Rails dividing Upper Transom, Center Panel & Lower Louvers
                let midRail1 = transomBottom
                let midRail2 = sz.height * 0.68
                for ry in [midRail1, midRail2] {
                    let railRect = CGRect(x: frameInset, y: ry - 4, width: sz.width - frameInset * 2, height: 8)
                    ctx.fill(Path(railRect), with: .color(Color(hex: "#341C0D")))
                    var hl = Path()
                    hl.move(to: CGPoint(x: railRect.minX, y: railRect.minY))
                    hl.addLine(to: CGPoint(x: railRect.maxX, y: railRect.minY))
                    ctx.stroke(hl, with: .color(Color(hex: "#F0C37C").opacity(0.28)), lineWidth: 1)
                }

                // Center Panel vertical decorative stiles
                let centerTop = midRail1 + 6
                let centerBottom = midRail2 - 6
                let centerMidX = sz.width * 0.5
                var cLine = Path()
                cLine.move(to: CGPoint(x: centerMidX, y: centerTop))
                cLine.addLine(to: CGPoint(x: centerMidX, y: centerBottom))
                ctx.stroke(cLine, with: .color(Color(hex: "#3A200E").opacity(0.55)), lineWidth: 2)

                // Lower Timber Louvers (hikido-louvers)
                let louverTop = midRail2 + 10
                let louverBottom = sz.height - frameInset - 8
                let louverSteps = 8
                for i in 0..<louverSteps {
                    let y = louverTop + (louverBottom - louverTop) * CGFloat(i) / CGFloat(louverSteps)
                    var lp = Path()
                    lp.move(to: CGPoint(x: frameInset + 8, y: y))
                    lp.addLine(to: CGPoint(x: sz.width - frameInset - 8, y: y))
                    ctx.stroke(lp, with: .color(Color(hex: "#231208").opacity(0.75)), lineWidth: 2.2)
                    var lhl = Path()
                    lhl.move(to: CGPoint(x: frameInset + 8, y: y + 2))
                    lhl.addLine(to: CGPoint(x: sz.width - frameInset - 8, y: y + 2))
                    ctx.stroke(lhl, with: .color(Color(hex: "#D59C55").opacity(0.22)), lineWidth: 1)
                }
            }

            // Recessed Bronze-Gold Door Handle (Hikite) near the center seam
            HStack {
                if isLeft { Spacer() }
                VStack {
                    Spacer().frame(height: height * 0.49)
                    ZStack {
                        // Warm halo glow when ready
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(hex: "#FFE08F").opacity(isReady ? (readyPulse ? 0.52 : 0.24) : 0.0))
                            .frame(width: 22, height: 56)
                            .blur(radius: 7)

                        // Dark bronze-gold handle plate
                        RoundedRectangle(cornerRadius: 4)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "#664C2C"), Color(hex: "#271C13"), Color(hex: "#120C08"), Color(hex: "#463119")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 12, height: 46)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(
                                        Color(hex: "#FFE099").opacity(isPressing ? 0.9 : (isReady ? 0.62 : 0.25)),
                                        lineWidth: 1.1
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .fill(Color(hex: "#FFDC8A").opacity(isReady ? 0.78 : 0.35))
                                    .frame(width: 2.5, height: 22)
                            )
                    }
                    .padding(.horizontal, 16)
                    Spacer()
                }
                if !isLeft { Spacer() }
            }

            // Inner Center Seam Edge Shadow / Highlight
            HStack {
                if isLeft { Spacer() }
                Rectangle()
                    .fill(Color(hex: "#1B0E06").opacity(0.85))
                    .frame(width: 2.5)
                if !isLeft { Spacer() }
            }
        }
        .frame(width: width, height: height)
    }

    // MARK: - Glowing Vertical Center Seam

    private func centerSeamLight(height: CGFloat) -> some View {
        ZStack {
            // Soft outer warm bleed
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color.clear,
                            Color(hex: "#FFD782").opacity(isPressing ? 0.92 : (isReady ? (readyPulse ? 0.58 : 0.28) : 0.14)),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: isPressing ? 16 : (isReady ? 10 : 5), height: height * 0.92)
                .blur(radius: isPressing ? 7 : 5)

            // Crisp golden light slit
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color.clear,
                            Color(hex: "#FFF9E4").opacity(isPressing ? 1.0 : (isReady ? 0.85 : 0.32)),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: isPressing ? 3.5 : 1.8, height: height * 0.94)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Top Timber Eaves, Shimenawa Rope, Swaying Chochin Lantern & Ume Branch

    private func hikidoEavesAndDecor(width: CGFloat, eavesHeight: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            // Layered Dark Cypress Timber Eaves + Rafters
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    LinearGradient(
                        colors: [Color(hex: "#1E1510"), Color(hex: "#110B08")],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    // Subtle Wooden Rafters (Taruki)
                    HStack(spacing: 22) {
                        ForEach(0..<14, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(hex: "#2C1D14").opacity(0.85))
                                .frame(width: 8, height: 14)
                        }
                    }
                    .padding(.bottom, 6)
                }
                .frame(height: eavesHeight)

                // Warm gilded eaves trim
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#6B421B"), Color(hex: "#E6BC72").opacity(0.65), Color(hex: "#6B421B")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 2)
            }

            // Shimenawa Braided Golden Rope + 4 Crisp White Paper Shide
            Canvas { ctx, sz in
                let startY = eavesHeight - 6
                var rope = Path()
                rope.move(to: CGPoint(x: -10, y: startY))
                rope.addQuadCurve(
                    to: CGPoint(x: sz.width + 10, y: startY),
                    control: CGPoint(x: sz.width * 0.5, y: startY + 34)
                )

                // Rope shadow
                ctx.stroke(
                    rope.offsetBy(dx: 0, dy: 3),
                    with: .color(Color.black.opacity(0.55)),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )

                // Main braided gold-straw rope
                ctx.stroke(
                    rope,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(hex: "#7A481B"),
                            Color(hex: "#E5B968"),
                            Color(hex: "#F6DC99"),
                            Color(hex: "#E5B968"),
                            Color(hex: "#7A481B")
                        ]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: sz.width, y: 0)
                    ),
                    style: StrokeStyle(lineWidth: 10.5, lineCap: .round)
                )

                // 4 Authentic Folded Stepped Paper Shide (folded washi trapezoids, not lightning bolts)
                let positions: [CGFloat] = [0.25, 0.42, 0.58, 0.75]
                for frac in positions {
                    let x = sz.width * frac
                    let t = frac
                    let cy = (1 - t) * (1 - t) * startY + 2 * (1 - t) * t * (startY + 34) + t * t * startY

                    // 3 folded stepped paper segments
                    let seg1 = Path { p in
                        p.move(to: CGPoint(x: x - 3.5, y: cy + 2))
                        p.addLine(to: CGPoint(x: x + 3.5, y: cy + 2))
                        p.addLine(to: CGPoint(x: x + 5.5, y: cy + 12))
                        p.addLine(to: CGPoint(x: x - 2.0, y: cy + 12))
                        p.closeSubpath()
                    }
                    let seg2 = Path { p in
                        p.move(to: CGPoint(x: x - 2.0, y: cy + 11))
                        p.addLine(to: CGPoint(x: x + 5.5, y: cy + 11))
                        p.addLine(to: CGPoint(x: x + 2.5, y: cy + 22))
                        p.addLine(to: CGPoint(x: x - 5.5, y: cy + 22))
                        p.closeSubpath()
                    }
                    let seg3 = Path { p in
                        p.move(to: CGPoint(x: x - 5.5, y: cy + 21))
                        p.addLine(to: CGPoint(x: x + 2.5, y: cy + 21))
                        p.addLine(to: CGPoint(x: x + 5.0, y: cy + 33))
                        p.addLine(to: CGPoint(x: x - 3.5, y: cy + 33))
                        p.closeSubpath()
                    }

                    for seg in [seg1, seg2, seg3] {
                        ctx.fill(seg.offsetBy(dx: 1.2, dy: 2.0), with: .color(Color.black.opacity(0.28)))
                    }
                    ctx.fill(seg1, with: .color(Color(hex: "#FBF8F0")))
                    ctx.fill(seg2, with: .color(Color(hex: "#EDE6D6")))
                    ctx.fill(seg3, with: .color(Color(hex: "#FBF8F0")))
                }
            }
            .frame(width: width, height: eavesHeight + 56)

            // Subtle Winter Ume (Plum Blossom) Branch on upper-right
            Canvas { ctx, sz in
                var branch = Path()
                branch.move(to: CGPoint(x: sz.width, y: eavesHeight + 8))
                branch.addQuadCurve(
                    to: CGPoint(x: sz.width - 78, y: eavesHeight + 48),
                    control: CGPoint(x: sz.width - 36, y: eavesHeight + 20)
                )
                ctx.stroke(branch, with: .color(Color(hex: "#261710")), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))

                var twig = Path()
                twig.move(to: CGPoint(x: sz.width - 42, y: eavesHeight + 25))
                twig.addLine(to: CGPoint(x: sz.width - 54, y: eavesHeight + 54))
                ctx.stroke(twig, with: .color(Color(hex: "#261710")), style: StrokeStyle(lineWidth: 2, lineCap: .round))

                let blossoms: [(CGFloat, CGFloat, CGFloat)] = [
                    (sz.width - 74, eavesHeight + 46, 5.5),
                    (sz.width - 54, eavesHeight + 54, 4.8),
                    (sz.width - 30, eavesHeight + 24, 5.0),
                    (sz.width - 18, eavesHeight + 38, 4.2)
                ]
                for (bx, by, br) in blossoms {
                    let rect = CGRect(x: bx - br, y: by - br, width: br * 2, height: br * 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(Color(hex: "#FFD9E2").opacity(0.88)))
                    let core = CGRect(x: bx - 1.5, y: by - 1.5, width: 3, height: 3)
                    ctx.fill(Path(ellipseIn: core), with: .color(Color(hex: "#F5C26B")))
                }
            }
            .frame(width: width, height: eavesHeight + 70)

            // Hanging 3D Vermilion Chochin Lantern ("蔵") on the left
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color(hex: "#3B2619"))
                    .frame(width: 2.2, height: 22)

                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color(hex: "#1A120E"))
                    .frame(width: 28, height: 6)

                ZStack {
                    // Warm multi-layer lantern aura
                    Circle()
                        .fill(Color(hex: "#FFBE5C").opacity(0.32))
                        .frame(width: 120, height: 120)
                        .blur(radius: 22)
                    Circle()
                        .fill(Color(hex: "#EA4C2B").opacity(0.28))
                        .frame(width: 82, height: 82)
                        .blur(radius: 14)

                    // 3D Chochin Lantern Body with glowing golden core
                    Capsule()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(hex: "#FFEAA8"),
                                    Color(hex: "#F79B42"),
                                    Color(hex: "#C93524"),
                                    Color(hex: "#6B150E")
                                ],
                                center: UnitPoint(x: 0.48, y: 0.45),
                                startRadius: 3,
                                endRadius: 36
                            )
                        )
                        .frame(width: 48, height: 64)
                        .overlay(
                            // Subtle horizontal bamboo ribs
                            VStack(spacing: 9) {
                                ForEach(0..<5, id: \.self) { _ in
                                    Rectangle()
                                        .fill(Color(hex: "#4A0F0A").opacity(0.28))
                                        .frame(height: 1)
                                }
                            }
                            .clipShape(Capsule())
                        )
                        .overlay(
                            Text("蔵")
                                .font(.system(size: 21, weight: .black, design: .serif))
                                .foregroundStyle(Color(hex: "#1E0D08").opacity(0.88))
                                .shadow(color: Color(hex: "#FFE49E").opacity(0.45), radius: 2)
                        )
                        .shadow(color: Color(hex: "#FF9F45").opacity(0.5), radius: 10)
                }
                .frame(width: 56, height: 68)

                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color(hex: "#1A120E"))
                    .frame(width: 24, height: 5)

                // Golden ring & crimson-gold tassel
                Circle()
                    .stroke(Color(hex: "#E8BC68"), lineWidth: 1.5)
                    .frame(width: 6, height: 6)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#E8BC68"), Color(hex: "#B83222")],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 4, height: 18)
            }
            .rotationEffect(.degrees(lanternSway ? 2.8 : -2.8), anchor: .top)
            .offset(x: 22, y: eavesHeight - 4)
        }
    }

    // MARK: - Bottom Timber Threshold Sill & Stone Walkway

    private func bottomWalkwayAndSill(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .top) {
            // Dark stone temple entrance walkway
            LinearGradient(
                colors: [
                    Color(hex: "#1A1411"),
                    Color(hex: "#120E0C"),
                    Color(hex: "#0A0807")
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Warm golden reflection pool spilling onto the stone from center seam
            RadialGradient(
                colors: [
                    Color(hex: "#FFD982").opacity(isReady ? (readyPulse ? 0.30 : 0.16) : 0.10),
                    Color(hex: "#C9752B").opacity(0.08),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.0),
                startRadius: 4,
                endRadius: width * 0.42
            )

            // Timber Threshold Sill (Shikii)
            VStack(spacing: 0) {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#4B2E19"), Color(hex: "#28170C")],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 12)
                Rectangle()
                    .fill(Color(hex: "#E5BA70").opacity(0.18))
                    .frame(height: 1)
            }
        }
        .frame(width: width, height: height)
    }

    // MARK: - Ambient Floating Golden Motes & Subtle Winter Snow

    private var ambientParticlesLayer: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, sz in
                // 14 subtle drifting particles (warm lantern motes + faint winter snow)
                for i in 0..<14 {
                    let seed = Double(i) * 1.6180339
                    let isWarmMote = i % 2 == 0
                    let speed = isWarmMote ? 14.0 : 22.0
                    let baseX = (sin(seed * 4.3) * 0.5 + 0.5) * sz.width
                    let driftX = sin(t * 0.7 + seed * 3.0) * 16.0
                    let rawY = isWarmMote
                        ? (sz.height - (t * speed + seed * 120.0).truncatingRemainder(dividingBy: sz.height))
                        : ((t * speed + seed * 140.0).truncatingRemainder(dividingBy: sz.height))
                    let x = baseX + driftX
                    let warmRadius: CGFloat = 1.4 + CGFloat(i % 3) * 0.6
                    let snowRadius: CGFloat = 1.2 + CGFloat(i % 2) * 0.7
                    let radius: CGFloat = isWarmMote ? warmRadius : snowRadius
                    let alpha = isWarmMote ? (0.28 + 0.22 * sin(t * 1.8 + seed)) : 0.22
                    let color = isWarmMote ? Color(hex: "#FFE196").opacity(alpha) : Color(hex: "#E4EEFF").opacity(alpha)
                    ctx.fill(Path(ellipseIn: CGRect(x: x - radius, y: rawY - radius, width: radius * 2, height: radius * 2)), with: .color(color))
                }
            }
        }
    }

    // MARK: - Frameless Bottom CTA (Progress Bar -> Breathing "Tap to open door")

    private var bottomCTAArea: some View {
        VStack(spacing: 8) {
            if !isReady {
                // Loading / Update Check / Syncing state
                VStack(spacing: 8) {
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.14))
                            .frame(width: 176, height: 3.5)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "#F28B38"), Color(hex: "#FFE296")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(14, 176 * progress), height: 3.5)
                            .shadow(color: Color(hex: "#FFD982").opacity(0.65), radius: 5)
                    }

                    Text(statusText.isEmpty ? (store.isThai ? "กำลังเตรียมข้อมูล..." : "Preparing...") : statusText)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: "#F5E6C8").opacity(0.82))
                        .tracking(0.6)
                }
                .transition(.opacity)
            } else {
                // Ready state — breathing frameless golden prompt waiting for user tap
                VStack(spacing: 6) {
                    Text(store.isThai ? "แตะเพื่อเปิดประตู" : "Tap to open door")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(hex: "#FFF6DC"), Color(hex: "#FFD882")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .shadow(color: Color(hex: "#FFB84D").opacity(0.72), radius: 8)
                        .opacity(ctaBreathe ? 1.0 : 0.36)

                    if let newVer = store.availableAppUpdateVersion {
                        Text(store.isThai ? "มีอัปเดตใหม่ v\(newVer) ใน SideStore" : "Update v\(newVer) available in SideStore")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(hex: "#FFE3A3").opacity(0.82))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                            .background(Color(hex: "#3B220F").opacity(0.65), in: Capsule())
                            .overlay(Capsule().stroke(Color(hex: "#FFD882").opacity(0.35), lineWidth: 0.8))
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(minHeight: 54)
    }
}
