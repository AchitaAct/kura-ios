import SwiftUI
import UIKit
import CoreMotion

/// Real-time pendulum + CoreMotion tilt physics engine for the Dark Sealed-Deity Kura Vault Corridor.
final class KuraVaultPhysicsEngine: ObservableObject {
    private let motionManager = CMMotionManager()
    private var lastTimestamp: TimeInterval = 0

    // Smoothed device gravity tilt (-1...1)
    @Published var tiltX: CGFloat = 0
    @Published var tiltY: CGFloat = 0

    // Independent damped pendulum states (angle in degrees, angular velocity)
    @Published var lanternAngle: Double = 0
    private var lanternVel: Double = 0

    @Published var bellAngle: Double = 0
    private var bellVel: Double = 0

    @Published var shideAngles: [Double] = [0, 0, 0, 0]
    private var shideVels: [Double] = [0, 0, 0, 0]

    // Subtle realistic lantern flame flicker (0.88...1.06)
    @Published var flameFlicker: Double = 1.0

    private var rawTiltX: CGFloat = 0
    private var rawTiltY: CGFloat = 0

    func start() {
        guard motionManager.isAccelerometerAvailable else { return }
        motionManager.accelerometerUpdateInterval = 1.0 / 60.0
        motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let acc = data?.acceleration else { return }
            self.rawTiltX = max(-1.0, min(1.0, CGFloat(acc.x)))
            self.rawTiltY = max(-1.0, min(1.0, CGFloat(acc.y + 0.72)))
        }
    }

    func stop() {
        motionManager.stopAccelerometerUpdates()
    }

    func triggerShockwave() {
        lanternVel += 120.0
        bellVel -= 150.0
        shideVels = [215, -245, 235, -200]
    }

    func step(date: Date) {
        let now = date.timeIntervalSince1970
        if lastTimestamp == 0 {
            lastTimestamp = now
            return
        }
        let dt = min(0.033, max(0.004, now - lastTimestamp))
        lastTimestamp = now

        tiltX += (rawTiltX - tiltX) * 0.14
        tiltY += (rawTiltY - tiltY) * 0.14

        // Organic candle/lantern flame breath
        flameFlicker = 0.96 + sin(now * 3.1) * 0.035 + sin(now * 7.3 + 1.1) * 0.02

        let breeze = sin(now * 1.15) * 1.8 + sin(now * 2.4 + 0.7) * 0.9
        let targetTiltDeg = Double(-tiltX) * 26.0

        // 1. Heavy Red Chōchin Lantern
        let lanternTarget = targetTiltDeg * 0.95 + breeze * 0.9
        let lanternAcc = (lanternTarget - lanternAngle) * 16.0 - lanternVel * 2.4
        lanternVel += lanternAcc * dt
        lanternAngle += lanternVel * dt

        // 2. Antique Brass Suzu Shrine Bell
        let bellTarget = targetTiltDeg * 0.85 + breeze * 0.65
        let bellAcc = (bellTarget - bellAngle) * 24.0 - bellVel * 2.9
        bellVel += bellAcc * dt
        bellAngle += bellVel * dt

        // 3. Four Independent White Paper Shide Zigzags
        let stiffness: [Double] = [34, 41, 38, 32]
        let dampings: [Double] = [2.6, 2.3, 2.5, 2.8]
        for i in 0..<4 {
            let phaseBreeze = sin(now * (2.1 + Double(i) * 0.45) + Double(i) * 1.3) * 4.2
            let target = targetTiltDeg * 1.15 + phaseBreeze
            let acc = (target - shideAngles[i]) * stiffness[i] - shideVels[i] * dampings[i]
            shideVels[i] += acc * dt
            shideAngles[i] += shideVels[i] * dt
        }
    }
}

/// 100% Pure SwiftUI Craft: Dark Midnight 1-Point Perspective Corridor Leading to the Sealed Kura Vault
/// Zero AI images — perspective walls, warm wall-mounted Andon sconces, realistic volumetric lighting,
/// real CoreMotion pendulum physics, outward 3D door swing, and high-momentum corridor camera surge.
struct SplashView: View {
    @EnvironmentObject private var store: KuraStore
    var onFinished: () -> Void

    @StateObject private var physics = KuraVaultPhysicsEngine()

    @State private var isReady: Bool = false
    @State private var isOpening: Bool = false
    @State private var isPressing: Bool = false
    @State private var unsealGlow: Double = 0.0
    @State private var doorOpenAngle: Double = 0.0
    @State private var cameraZoom: CGFloat = 1.0
    @State private var outsideFloodOpacity: Double = 0.0
    @State private var sceneOpacity: Double = 1.0
    @State private var talismanSplit: CGFloat = 0.0
    @State private var ctaBreathe: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            // Recessed 1-point perspective doorway framed by left/right corridor walls!
            let doorAreaWidth = min(w * 0.50, 224)
            let doorAreaHeight = min(h * 0.41, 360)
            let halfDoorW = doorAreaWidth / 2.0
            let doorTopY = h * 0.285
            let doorBottomY = doorTopY + doorAreaHeight
            let doorLeftX = (w - doorAreaWidth) / 2.0
            let doorRightX = doorLeftX + doorAreaWidth

            TimelineView(.animation) { timeline in
                let _ = updatePhysics(timeline.date)

                ZStack {
                    // 0. Deepest Sumi-Ink Void
                    Color(hex: "#040303").ignoresSafeArea()

                    // 1. Outside New Year Dawn Light (visible behind doors as they push outward!)
                    ZStack {
                        LinearGradient(
                            colors: [
                                Color(hex: "#FFF9EA"),
                                Color(hex: "#FCD38D"),
                                Color(hex: "#E8893A"),
                                Color(hex: "#381B0D")
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        RadialGradient(
                            colors: [
                                Color(hex: "#FFFDF5").opacity(0.95),
                                Color(hex: "#FBBF64").opacity(0.60),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: w * 0.72
                        )
                    }
                    .frame(width: doorAreaWidth + 16, height: doorAreaHeight + 16)
                    .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)
                    .opacity(isOpening ? 1.0 : (0.42 + unsealGlow * 0.58))

                    // 2. Full 1-Point Perspective Corridor Scene (rushes past camera on zoom surge!)
                    ZStack {
                        // 2a. Perspective Ceiling, Left/Right Recessed Corridor Walls, and Floorboards
                        perspectiveCorridorArchitecture(
                            w: w,
                            h: h,
                            doorLeftX: doorLeftX,
                            doorRightX: doorRightX,
                            doorTopY: doorTopY,
                            doorBottomY: doorBottomY,
                            flicker: physics.flameFlicker,
                            crackGlow: isOpening ? 1.0 : (0.52 + unsealGlow * 0.48)
                        )

                        // 2b. Heavy Dark Timber Doorway Frame (recessed end of corridor)
                        vaultDoorFrame(w: w, doorW: doorAreaWidth, doorH: doorAreaHeight, topY: doorTopY)

                        // 3. Heavy Dark Cedar Double Vault Doors (Push OUTWARD in 3D!)
                        HStack(spacing: 0) {
                            vaultDoorLeaf(isLeft: true, width: halfDoorW, height: doorAreaHeight)
                                .rotation3DEffect(
                                    .degrees(doorOpenAngle),
                                    axis: (x: 0, y: 1, z: 0),
                                    anchor: .leading,
                                    anchorZ: 0,
                                    perspective: 0.42
                                )

                            vaultDoorLeaf(isLeft: false, width: halfDoorW, height: doorAreaHeight)
                                .rotation3DEffect(
                                    .degrees(-doorOpenAngle),
                                    axis: (x: 0, y: 1, z: 0),
                                    anchor: .trailing,
                                    anchorZ: 0,
                                    perspective: 0.42
                                )
                        }
                        .frame(width: doorAreaWidth, height: doorAreaHeight)
                        .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)

                        // 3b. Volumetric Center Divine Light Crack
                        ZStack {
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(hex: "#FFF8DC").opacity(0.0),
                                            Color(hex: "#FFE39A").opacity(0.65 + unsealGlow * 0.35),
                                            Color(hex: "#FFFDF5"),
                                            Color(hex: "#F59E0B").opacity(0.75)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: isOpening ? 18 : (5.0 + unsealGlow * 8.0), height: doorAreaHeight - 4)
                                .blur(radius: isOpening ? 12 : (4.5 + unsealGlow * 5.0))

                            Rectangle()
                                .fill(Color(hex: "#FFFDF5").opacity(0.95))
                                .frame(width: isOpening ? 4 : 1.5, height: doorAreaHeight - 10)
                        }
                        .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)
                        .opacity(doorOpenAngle > 22 ? 0 : 1)

                        // 4. Sacred Sealing Talisman (`蔵封` Ofuda) — Splits & Flutters Away on Tap
                        sealingTalismanOverlay(centerX: w / 2, centerY: doorTopY + doorAreaHeight * 0.38)

                        // 5. Overhead Shimenawa Straw Rope + Pine Sprigs + 4 Physics Shide Zigzags
                        shimenawaAssembly(w: w, doorW: doorAreaWidth, y: doorTopY - 22)

                        // 6. Antique Brass Suzu Shrine Bell + Red-White Cord (Real Pendulum Physics!)
                        suzuBellAssembly(x: w / 2, topY: doorTopY - 56)

                        // 7. Glowing Red Chōchin Lantern (`蔵`) on Left Arch (Real Pendulum Physics!)
                        chochinLanternAssembly(x: doorLeftX + 10, topY: doorTopY - 32)

                        // 8. Four Wall-Mounted Japanese Andon Sconces Along Perspective Corridor Walls!
                        corridorWallSconces(
                            w: w,
                            h: h,
                            doorLeftX: doorLeftX,
                            doorRightX: doorRightX,
                            doorTopY: doorTopY,
                            doorBottomY: doorBottomY,
                            flicker: physics.flameFlicker
                        )

                        // 9. Floating Warm Spirit Dust Motes (caught in lantern & crack light beams!)
                        spiritDustMotes(w: w, h: h, time: timeline.date.timeIntervalSince1970)

                        // 10. Realistic Atmospheric Depth Vignette
                        RadialGradient(
                            colors: [
                                Color.clear,
                                Color.black.opacity(0.24),
                                Color.black.opacity(0.72)
                            ],
                            center: UnitPoint(x: 0.5 + physics.tiltX * 0.04, y: 0.46),
                            startRadius: w * 0.28,
                            endRadius: h * 0.64
                        )
                        .allowsHitTesting(false)
                    }
                    // High-momentum corridor surge straight through the unsealed doors!
                    .scaleEffect(cameraZoom, anchor: UnitPoint(x: 0.5, y: 0.49))
                    .offset(x: physics.tiltX * -8, y: physics.tiltY * -5)

                    // 11. Warm New Year Light Flood on Surge Exit
                    RadialGradient(
                        colors: [
                            Color(hex: "#FFF9E8"),
                            Color(hex: "#FDE2A8").opacity(0.92),
                            Color(hex: "#EA580C").opacity(0.35)
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: h * 0.72
                    )
                    .ignoresSafeArea()
                    .opacity(outsideFloodOpacity)
                    .allowsHitTesting(false)

                    // 12. Minimalist Bottom Prompt
                    VStack(spacing: 8) {
                        Spacer()
                        if isReady && !isOpening {
                            VStack(spacing: 6) {
                                Text(store.isThai ? "แตะเพื่อเปิดประตูคลัง" : "Tap to unseal vault")
                                    .font(store.appFont(size: 13.5, weight: .semibold))
                                    .tracking(0.8)
                                    .foregroundStyle(Color(hex: "#F8E7C2"))
                                    .shadow(color: Color(hex: "#EA580C").opacity(0.75), radius: 10)
                                    .opacity(ctaBreathe ? 0.96 : 0.42)

                                if let newVer = store.availableAppUpdateVersion {
                                    Text(store.isThai ? "มีอัปเดต v\(newVer) บน SideStore" : "v\(newVer) update on SideStore")
                                        .font(store.appFont(size: 11, weight: .medium))
                                        .foregroundStyle(Color(hex: "#FDE3A7").opacity(0.88))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 4)
                                        .background(Color(hex: "#2A180B").opacity(0.75), in: Capsule())
                                        .overlay(Capsule().stroke(Color(hex: "#F59E0B").opacity(0.35), lineWidth: 0.8))
                                }
                            }
                            .padding(.bottom, max(36, geo.safeAreaInsets.bottom + 24))
                            .transition(.opacity)
                        }
                    }
                }
                .opacity(sceneOpacity)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            guard isReady && !isOpening else { return }
                            if !isPressing {
                                withAnimation(.easeOut(duration: 0.14)) {
                                    isPressing = true
                                    unsealGlow = 0.45
                                }
                            }
                        }
                        .onEnded { _ in
                            guard isReady && !isOpening else { return }
                            openVaultWithMomentum()
                        }
                )
            }
        }
        .ignoresSafeArea()
        .onAppear {
            physics.start()
            Task { await store.performBackgroundLaunchSync() }
            Task {
                try? await Task.sleep(nanoseconds: 650_000_000)
                await MainActor.run {
                    withAnimation(.easeOut(duration: 0.45)) {
                        isReady = true
                    }
                    withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                        ctaBreathe = true
                    }
                }
            }
        }
        .onDisappear {
            physics.stop()
        }
    }

    private func updatePhysics(_ date: Date) {
        DispatchQueue.main.async {
            physics.step(date: date)
        }
    }

    // MARK: - Unseal + Outward 3D Door Swing + High-Momentum Corridor Surge

    private func openVaultWithMomentum() {
        guard !isOpening else { return }
        isOpening = true

        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        physics.triggerShockwave()

        withAnimation(.easeOut(duration: 0.22)) {
            unsealGlow = 1.0
            talismanSplit = 1.0
        }

        // Heavy doors push outward + high-momentum surge down the perspective corridor (1.0 -> 3.15x!)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.timingCurve(0.22, 0.85, 0.26, 1.0, duration: 0.88)) {
                doorOpenAngle = 78.0
            }
            withAnimation(.timingCurve(0.46, 0.04, 0.22, 1.0, duration: 0.94)) {
                cameraZoom = 3.15
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) {
            withAnimation(.easeIn(duration: 0.36)) {
                outsideFloodOpacity = 0.88
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.82) {
            withAnimation(.easeOut(duration: 0.30)) {
                sceneOpacity = 0.0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.12) {
            physics.stop()
            onFinished()
        }
    }

    // MARK: - 1-Point Perspective Corridor Architecture (Ceiling + Angled Walls + Glossy Floorboards)

    private func perspectiveCorridorArchitecture(
        w: CGFloat,
        h: CGFloat,
        doorLeftX: CGFloat,
        doorRightX: CGFloat,
        doorTopY: CGFloat,
        doorBottomY: CGFloat,
        flicker: Double,
        crackGlow: Double
    ) -> some View {
        let frameLeft = doorLeftX - 14
        let frameRight = doorRightX + 14
        let frameTop = doorTopY - 16
        let frameBottom = doorBottomY + 4

        return ZStack {
            Canvas { ctx, size in
                let tl = CGPoint(x: 0, y: 0)
                let tr = CGPoint(x: size.width, y: 0)
                let bl = CGPoint(x: 0, y: size.height)
                let br = CGPoint(x: size.width, y: size.height)

                let itl = CGPoint(x: frameLeft, y: frameTop)
                let itr = CGPoint(x: frameRight, y: frameTop)
                let ibl = CGPoint(x: frameLeft, y: frameBottom)
                let ibr = CGPoint(x: frameRight, y: frameBottom)

                // 1. CEILING TRAPEZOID (dark vaulted timber rafters converging to lintel)
                var ceilPath = Path()
                ceilPath.move(to: tl); ceilPath.addLine(to: tr); ceilPath.addLine(to: itr); ceilPath.addLine(to: itl); ceilPath.closeSubpath()
                ctx.fill(ceilPath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#050303"), Color(hex: "#160E09")]),
                    startPoint: CGPoint(x: size.width / 2, y: 0),
                    endPoint: CGPoint(x: size.width / 2, y: frameTop)
                ))

                // Converging ceiling rafters
                for i in 0...8 {
                    let t = CGFloat(i) / 8.0
                    var p = Path()
                    p.move(to: CGPoint(x: t * size.width, y: 0))
                    p.addLine(to: CGPoint(x: frameLeft + t * (frameRight - frameLeft), y: frameTop))
                    ctx.stroke(p, with: .color(Color(hex: "#261810").opacity(0.65)), lineWidth: 5)
                    ctx.stroke(p, with: .color(Color.black.opacity(0.85)), lineWidth: 1.4)
                }
                // Cross-beams receding in depth
                for d in [0.22, 0.54, 0.80] as [CGFloat] {
                    let y = d * frameTop
                    let lx = d * frameLeft
                    let rx = size.width - d * (size.width - frameRight)
                    var cb = Path()
                    cb.move(to: CGPoint(x: lx, y: y))
                    cb.addLine(to: CGPoint(x: rx, y: y))
                    ctx.stroke(cb, with: .color(Color(hex: "#1C110B")), lineWidth: (1.2 - d * 0.6) * 14)
                    ctx.stroke(cb, with: .color(Color(hex: "#523620").opacity(0.24)), lineWidth: 1.0)
                }

                // 2. LEFT & RIGHT ANGLED PERSPECTIVE CORRIDOR WALLS
                var leftWall = Path()
                leftWall.move(to: tl); leftWall.addLine(to: itl); leftWall.addLine(to: ibl); leftWall.addLine(to: bl); leftWall.closeSubpath()
                ctx.fill(leftWall, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#0A0705"), Color(hex: "#1A120C"), Color(hex: "#23170F")]),
                    startPoint: CGPoint(x: 0, y: size.height * 0.5),
                    endPoint: CGPoint(x: frameLeft, y: size.height * 0.5)
                ))

                var rightWall = Path()
                rightWall.move(to: tr); rightWall.addLine(to: itr); rightWall.addLine(to: ibr); rightWall.addLine(to: br); rightWall.closeSubpath()
                ctx.fill(rightWall, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#0A0705"), Color(hex: "#1A120C"), Color(hex: "#23170F")]),
                    startPoint: CGPoint(x: size.width, y: size.height * 0.5),
                    endPoint: CGPoint(x: frameRight, y: size.height * 0.5)
                ))

                // Perspective timber wainscoting rail + receding vertical wooden pillars along both corridor walls
                for isLeft in [true, false] {
                    let nearTop = isLeft ? tl : tr
                    let nearBot = isLeft ? bl : br
                    let farTop = isLeft ? itl : itr
                    let farBot = isLeft ? ibl : ibr

                    // Wainscoting chair-rail line (lower 42% wood paneling, upper plaster)
                    let railNearY = nearTop.y + (nearBot.y - nearTop.y) * 0.58
                    let railFarY = farTop.y + (farBot.y - farTop.y) * 0.58
                    var rail = Path()
                    rail.move(to: CGPoint(x: nearTop.x, y: railNearY))
                    rail.addLine(to: CGPoint(x: farTop.x, y: railFarY))
                    ctx.stroke(rail, with: .color(Color(hex: "#0E0805")), lineWidth: 5)
                    ctx.stroke(rail, with: .color(Color(hex: "#78502D").opacity(0.26)), lineWidth: 1.0)

                    // Vertical wooden corridor posts receding in depth
                    for d in [0.22, 0.54, 0.80] as [CGFloat] {
                        let px = nearTop.x + (farTop.x - nearTop.x) * d
                        let pyTop = nearTop.y + (farTop.y - nearTop.y) * d
                        let pyBot = nearBot.y + (farBot.y - nearBot.y) * d
                        let postW = max(3, (1.15 - d * 0.65) * 12)
                        var post = Path()
                        post.move(to: CGPoint(x: px, y: pyTop))
                        post.addLine(to: CGPoint(x: px, y: pyBot))
                        ctx.stroke(post, with: .color(Color(hex: "#120B07")), lineWidth: postW)
                        // Subtle warm inner edge highlight facing corridor light
                        let edgeX = px + (isLeft ? postW * 0.45 : -postW * 0.45)
                        var hl = Path()
                        hl.move(to: CGPoint(x: edgeX, y: pyTop))
                        hl.addLine(to: CGPoint(x: edgeX, y: pyBot))
                        ctx.stroke(hl, with: .color(Color(hex: "#B57B42").opacity(0.24 * flicker)), lineWidth: 1.0)
                    }

                    // Corner ambient occlusion seams (wall-floor & wall-ceiling)
                    var seamBot = Path()
                    seamBot.move(to: nearBot); seamBot.addLine(to: farBot)
                    ctx.stroke(seamBot, with: .color(.black.opacity(0.82)), lineWidth: 4.5)
                    var seamTop = Path()
                    seamTop.move(to: nearTop); seamTop.addLine(to: farTop)
                    ctx.stroke(seamTop, with: .color(.black.opacity(0.75)), lineWidth: 4.0)
                }

                // 3. PERSPECTIVE WOODEN FLOORBOARDS (leading from viewer straight to vault threshold!)
                var floorPath = Path()
                floorPath.move(to: ibl); floorPath.addLine(to: ibr); floorPath.addLine(to: br); floorPath.addLine(to: bl); floorPath.closeSubpath()
                ctx.fill(floorPath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#21150D"), Color(hex: "#120B07"), Color(hex: "#060403")]),
                    startPoint: CGPoint(x: size.width / 2, y: frameBottom),
                    endPoint: CGPoint(x: size.width / 2, y: size.height)
                ))

                // Converging perspective floorboard planks
                let planks = 9
                for i in 0...planks {
                    let t = CGFloat(i) / CGFloat(planks)
                    let topX = frameLeft + t * (frameRight - frameLeft)
                    let botX = (t - 0.5) * size.width * 1.45 + size.width * 0.5
                    var p = Path()
                    p.move(to: CGPoint(x: topX, y: frameBottom))
                    p.addLine(to: CGPoint(x: botX, y: size.height))
                    ctx.stroke(p, with: .color(.black.opacity(0.72)), lineWidth: 1.8)
                    var sheen = Path()
                    sheen.move(to: CGPoint(x: topX + 1.2, y: frameBottom))
                    sheen.addLine(to: CGPoint(x: botX + 1.8, y: size.height))
                    ctx.stroke(sheen, with: .color(Color(hex: "#8A5E34").opacity(0.14)), lineWidth: 0.9)
                }

                // Horizontal floor plank joints (foreshortened perspective spacing)
                for fStep in [0.06, 0.16, 0.30, 0.49, 0.72] as [CGFloat] {
                    let y = frameBottom + fStep * (size.height - frameBottom)
                    let lx = frameLeft * (1.0 - fStep)
                    let rx = frameRight + (size.width - frameRight) * fStep
                    var hp = Path()
                    hp.move(to: CGPoint(x: lx, y: y))
                    hp.addLine(to: CGPoint(x: rx, y: y))
                    ctx.stroke(hp, with: .color(.black.opacity(0.45)), lineWidth: 1.2)
                }

                // Warm golden threshold light line
                var thresh = Path()
                thresh.move(to: CGPoint(x: frameLeft + 8, y: frameBottom))
                thresh.addLine(to: CGPoint(x: frameRight - 8, y: frameBottom))
                ctx.stroke(thresh, with: .color(Color(hex: "#FFE3A0").opacity(0.55 * crackGlow)), lineWidth: 2.5)
            }

            // Realistic specular light reflections on the polished perspective wooden floor!
            // Center golden light streak from vault door crack stretching toward viewer
            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(hex: "#FFE3A0").opacity(0.36 * crackGlow),
                            Color(hex: "#EA580C").opacity(0.14 * crackGlow),
                            Color.clear
                        ],
                        center: .top,
                        startRadius: 4,
                        endRadius: w * 0.46
                    )
                )
                .frame(width: w * 0.56, height: max(180, (h - frameBottom) * 0.85))
                .position(x: w / 2, y: frameBottom + (h - frameBottom) * 0.34)
                .allowsHitTesting(false)
        }
        .frame(width: w, height: h)
    }

    // MARK: - 4 Wall-Mounted Japanese Andon Sconces Along Left & Right Perspective Walls!

    private func corridorWallSconces(
        w: CGFloat,
        h: CGFloat,
        doorLeftX: CGFloat,
        doorRightX: CGFloat,
        doorTopY: CGFloat,
        doorBottomY: CGFloat,
        flicker: Double
    ) -> some View {
        let frameLeft = doorLeftX - 14
        let frameRight = doorRightX + 14
        let frameTop = doorTopY - 16
        let frameBottom = doorBottomY + 4

        // Two depth tiers along the corridor: Near pair (0.28) and Far pair (0.68)
        let tiers: [(depth: CGFloat, scale: CGFloat, glowRadius: CGFloat)] = [
            (0.28, 1.05, 118),
            (0.68, 0.66, 74)
        ]

        return ZStack {
            ForEach(0..<tiers.count, id: \.self) { tIdx in
                let tier = tiers[tIdx]
                let d = tier.depth
                let leftX = d * frameLeft
                let rightX = w - d * (w - frameRight)
                let topAtD = d * frameTop
                let botAtD = h - d * (h - frameBottom)
                let sconceY = topAtD + (botAtD - topAtD) * 0.44
                let floorReflectY = botAtD - (1.0 - d) * 18

                // Left Wall Sconce + Warm Wall Halo + Floor Reflection
                wallSconceUnit(isLeft: true, scale: tier.scale, glowRadius: tier.glowRadius, flicker: flicker)
                    .position(x: leftX + 6 * tier.scale, y: sconceY)

                // Floor specular amber pool under Left Sconce
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FFB85C").opacity(0.26 * flicker),
                                Color(hex: "#EA580C").opacity(0.08 * flicker),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: tier.glowRadius * 0.55
                        )
                    )
                    .frame(width: tier.glowRadius * 1.15, height: tier.glowRadius * 0.36)
                    .position(x: leftX + 34 * tier.scale, y: floorReflectY)
                    .allowsHitTesting(false)

                // Right Wall Sconce + Warm Wall Halo + Floor Reflection
                wallSconceUnit(isLeft: false, scale: tier.scale, glowRadius: tier.glowRadius, flicker: flicker)
                    .position(x: rightX - 6 * tier.scale, y: sconceY)

                // Floor specular amber pool under Right Sconce
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FFB85C").opacity(0.26 * flicker),
                                Color(hex: "#EA580C").opacity(0.08 * flicker),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: tier.glowRadius * 0.55
                        )
                    )
                    .frame(width: tier.glowRadius * 1.15, height: tier.glowRadius * 0.36)
                    .position(x: rightX - 34 * tier.scale, y: floorReflectY)
                    .allowsHitTesting(false)
            }
        }
        .allowsHitTesting(false)
    }

    private func wallSconceUnit(isLeft: Bool, scale: CGFloat, glowRadius: CGFloat, flicker: Double) -> some View {
        ZStack {
            // Wide soft warm amber light spill across the dark angled corridor wall
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(hex: "#FFCC70").opacity(0.38 * flicker),
                            Color(hex: "#EA580C").opacity(0.16 * flicker),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: glowRadius
                    )
                )
                .frame(width: glowRadius * 2, height: glowRadius * 2)

            // Wall-mounted wooden Andon lantern box (perspective-foreshortened)
            ZStack {
                // Dark cedar frame
                RoundedRectangle(cornerRadius: 3 * scale, style: .continuous)
                    .fill(Color(hex: "#180F0A"))
                    .frame(width: 24 * scale, height: 42 * scale)
                    .shadow(color: .black.opacity(0.75), radius: 5, y: 4)

                // Warm glowing shoji rice-paper core
                RoundedRectangle(cornerRadius: 2 * scale, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FFF9E2"),
                                Color(hex: "#FFCC70"),
                                Color(hex: "#E6842E")
                            ],
                            center: .center,
                            startRadius: 1,
                            endRadius: 20 * scale
                        )
                    )
                    .frame(width: 17 * scale, height: 32 * scale)
                    .opacity(0.92 * flicker)

                // Fine wooden kumiko lattice bars across lantern face
                VStack(spacing: 9 * scale) {
                    Rectangle().fill(Color(hex: "#26160D").opacity(0.75)).frame(width: 17 * scale, height: 1.2 * scale)
                    Rectangle().fill(Color(hex: "#26160D").opacity(0.75)).frame(width: 17 * scale, height: 1.2 * scale)
                }

                // Top & bottom wooden eaves cap
                VStack {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: "#100906")).frame(width: 28 * scale, height: 4.5 * scale)
                    Spacer()
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: "#100906")).frame(width: 26 * scale, height: 4 * scale)
                }
                .frame(height: 46 * scale)
            }
            // Perspective foreshortening matching the angled corridor wall!
            .rotation3DEffect(.degrees(isLeft ? 36 : -36), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        }
    }

    // MARK: - Door Frame, Cedar Vault Doors, Talisman & Physics Ornaments

    private func vaultDoorFrame(w: CGFloat, doorW: CGFloat, doorH: CGFloat, topY: CGFloat) -> some View {
        let pillarW: CGFloat = 14
        let leftX = (w - doorW) / 2 - pillarW / 2
        let rightX = (w + doorW) / 2 + pillarW / 2
        let midY = topY + doorH / 2
        return ZStack {
            ForEach([leftX, rightX], id: \.self) { px in
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#261810"), Color(hex: "#120B07"), Color(hex: "#080503")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: pillarW, height: doorH + 18)
                    .position(x: px, y: midY)
            }
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#2C1C12"), Color(hex: "#120B07")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: doorW + pillarW * 2 + 10, height: 16)
                .position(x: w / 2, y: topY - 8)
        }
    }

    private func vaultDoorLeaf(isLeft: Bool, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            LinearGradient(
                colors: isLeft
                    ? [Color(hex: "#1F140D"), Color(hex: "#2C1D13"), Color(hex: "#1C120B")]
                    : [Color(hex: "#1C120B"), Color(hex: "#261910"), Color(hex: "#160E09")],
                startPoint: .leading,
                endPoint: .trailing
            )

            Canvas { ctx, size in
                let plankCount = 4
                for i in 1..<plankCount {
                    let x = size.width * CGFloat(i) / CGFloat(plankCount)
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(p, with: .color(.black.opacity(0.55)), lineWidth: 1.4)
                    var hl = Path()
                    hl.move(to: CGPoint(x: x + 1.2, y: 0)); hl.addLine(to: CGPoint(x: x + 1.2, y: size.height))
                    ctx.stroke(hl, with: .color(Color(hex: "#78502E").opacity(0.18)), lineWidth: 0.8)
                }

                for g in 0..<22 {
                    let gx = size.width * CGFloat((g * 37 + (isLeft ? 5 : 19)) % 100) / 100.0
                    var gp = Path()
                    gp.move(to: CGPoint(x: gx, y: 0))
                    gp.addCurve(
                        to: CGPoint(x: gx + (g % 2 == 0 ? 3.5 : -3.5), y: size.height),
                        control1: CGPoint(x: gx + 4, y: size.height * 0.33),
                        control2: CGPoint(x: gx - 4, y: size.height * 0.66)
                    )
                    ctx.stroke(gp, with: .color(.black.opacity(0.14)), lineWidth: 0.9)
                }

                let strapYs: [CGFloat] = [size.height * 0.14, size.height * 0.84]
                let strapW = size.width * 0.44
                let strapH: CGFloat = 15
                for sy in strapYs {
                    let sx = isLeft ? 0 : (size.width - strapW)
                    let rect = CGRect(x: sx, y: sy - strapH / 2, width: strapW, height: strapH)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 2.5), with: .color(Color(hex: "#121010")))
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: 2.5), with: .color(Color(hex: "#52402F").opacity(0.45)), lineWidth: 0.8)
                    for r in 0..<3 {
                        let rx = sx + 8 + CGFloat(r) * (strapW - 18) / 2.0
                        let dot = CGRect(x: rx - 1.8, y: sy - 1.8, width: 3.6, height: 3.6)
                        ctx.fill(Path(ellipseIn: dot), with: .color(Color(hex: "#423730")))
                    }
                }

                let frameRect = CGRect(x: 0.5, y: 0.5, width: size.width - 1, height: size.height - 1)
                ctx.stroke(Path(frameRect), with: .color(Color(hex: "#090604")), lineWidth: 2.2)
            }

            // Live moving warm amber light cast by swinging Chōchin lantern onto left door
            if isLeft {
                RadialGradient(
                    colors: [
                        Color(hex: "#FF7838").opacity(0.28 * physics.flameFlicker),
                        Color(hex: "#F59E0B").opacity(0.10 * physics.flameFlicker),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.22 + CGFloat(physics.lanternAngle) * 0.008, y: 0.16),
                    startRadius: 6,
                    endRadius: width * 1.45
                )
                .allowsHitTesting(false)
            }

            // Antique Brass Ring Handle with tilt specular highlight
            let handleOffsetX: CGFloat = isLeft ? (width / 2 - 19) : -(width / 2 - 19)
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#B58A45"), Color(hex: "#61461F"), Color(hex: "#32230E")],
                            startPoint: UnitPoint(x: 0.2 + physics.tiltX * 0.3, y: 0.1),
                            endPoint: UnitPoint(x: 0.8 + physics.tiltX * 0.3, y: 0.9)
                        )
                    )
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Color(hex: "#E5BE75").opacity(0.5), lineWidth: 0.9))
                    .shadow(color: .black.opacity(0.65), radius: 3, y: 2)

                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [Color(hex: "#EAD08C"), Color(hex: "#785826")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2.5
                    )
                    .frame(width: 13, height: 13)
                    .offset(y: 6)
            }
            .offset(x: handleOffsetX, y: 10)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    private func sealingTalismanOverlay(centerX: CGFloat, centerY: CGFloat) -> some View {
        let stripW: CGFloat = 92
        let stripH: CGFloat = 30
        return ZStack {
            talismanHalf(isLeft: true, width: stripW / 2, height: stripH)
                .offset(x: -stripW / 4 - talismanSplit * 78, y: talismanSplit * 44)
                .rotationEffect(.degrees(-8 - Double(talismanSplit) * 42))
                .rotation3DEffect(.degrees(Double(talismanSplit) * 55), axis: (x: 0.4, y: 1, z: 0))
                .opacity(1.0 - Double(talismanSplit) * 0.92)

            talismanHalf(isLeft: false, width: stripW / 2, height: stripH)
                .offset(x: stripW / 4 + talismanSplit * 82, y: talismanSplit * 52)
                .rotationEffect(.degrees(-8 + Double(talismanSplit) * 48))
                .rotation3DEffect(.degrees(Double(-talismanSplit) * 58), axis: (x: 0.3, y: 1, z: 0))
                .opacity(1.0 - Double(talismanSplit) * 0.92)
        }
        .position(x: centerX, y: centerY)
        .allowsHitTesting(false)
    }

    private func talismanHalf(isLeft: Bool, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(LinearGradient(colors: [Color(hex: "#E8D9BC"), Color(hex: "#CBB896")], startPoint: .top, endPoint: .bottom))
                .overlay(Rectangle().stroke(Color(hex: "#523A24").opacity(0.45), lineWidth: 0.9))
            HStack(spacing: 3) {
                if isLeft {
                    RoundedRectangle(cornerRadius: 1.5)
                        .stroke(Color(hex: "#B93226").opacity(0.85), lineWidth: 1.1)
                        .frame(width: 8, height: 8)
                        .padding(.leading, 5)
                    Spacer()
                    Text("蔵")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundStyle(Color(hex: "#1F1610"))
                        .padding(.trailing, 3)
                } else {
                    Text("封")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundStyle(Color(hex: "#1F1610"))
                        .padding(.leading, 3)
                    Spacer()
                    RoundedRectangle(cornerRadius: 1.5)
                        .stroke(Color(hex: "#B93226").opacity(0.85), lineWidth: 1.1)
                        .frame(width: 8, height: 8)
                        .padding(.trailing, 5)
                }
            }
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.55), radius: 3, y: 2)
    }

    private func shimenawaAssembly(w: CGFloat, doorW: CGFloat, y: CGFloat) -> some View {
        let ropeSpan = min(w - 40, doorW + 56)
        let shideOffsets: [CGFloat] = [-0.34, -0.14, 0.14, 0.34]

        return ZStack {
            ForEach(0..<4, id: \.self) { idx in
                let sx = shideOffsets[idx] * ropeSpan
                shidePaperView()
                    .rotationEffect(.degrees(physics.shideAngles[idx]), anchor: .top)
                    .offset(x: sx, y: 15)
            }

            Canvas { ctx, size in
                let start = CGPoint(x: 10, y: 12)
                let end = CGPoint(x: size.width - 10, y: 12)
                let ctrl = CGPoint(x: size.width / 2, y: 32)

                var shadowPath = Path()
                shadowPath.move(to: CGPoint(x: start.x, y: start.y + 4))
                shadowPath.addQuadCurve(to: CGPoint(x: end.x, y: end.y + 4), control: CGPoint(x: ctrl.x, y: ctrl.y + 5))
                ctx.stroke(shadowPath, with: .color(.black.opacity(0.65)), style: StrokeStyle(lineWidth: 15, lineCap: .round))

                var ropePath = Path()
                ropePath.move(to: start)
                ropePath.addQuadCurve(to: end, control: ctrl)
                ctx.stroke(ropePath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#5E4624"), Color(hex: "#B59254"), Color(hex: "#5E4624")]),
                    startPoint: CGPoint(x: 0, y: 10),
                    endPoint: CGPoint(x: size.width, y: 10)
                ), style: StrokeStyle(lineWidth: 13.5, lineCap: .round))

                for i in 1..<20 {
                    let t = CGFloat(i) / 20.0
                    let inv = 1 - t
                    let px = inv * inv * start.x + 2 * inv * t * ctrl.x + t * t * end.x
                    let py = inv * inv * start.y + 2 * inv * t * ctrl.y + t * t * end.y
                    var twist = Path()
                    twist.move(to: CGPoint(x: px - 3.5, y: py - 6))
                    twist.addLine(to: CGPoint(x: px + 3.5, y: py + 6))
                    ctx.stroke(twist, with: .color(Color(hex: "#2D1E0E").opacity(0.68)), lineWidth: 1.6)
                }

                for side in [-1.0, 1.0] {
                    let base = CGPoint(x: size.width / 2 + CGFloat(side) * (size.width * 0.22), y: 18)
                    for k in -2...2 {
                        var needle = Path()
                        needle.move(to: base)
                        needle.addLine(to: CGPoint(x: base.x + CGFloat(k) * 6 + CGFloat(side) * 5, y: base.y - 14 - abs(CGFloat(k)) * 2))
                        ctx.stroke(needle, with: .color(Color(hex: "#1F3B26").opacity(0.85)), lineWidth: 1.8)
                    }
                }
            }
            .frame(width: ropeSpan, height: 46)
        }
        .position(x: w / 2, y: y)
        .allowsHitTesting(false)
    }

    private func shidePaperView() -> some View {
        Path { p in
            p.move(to: CGPoint(x: 6, y: 0))
            p.addLine(to: CGPoint(x: 13, y: 2))
            p.addLine(to: CGPoint(x: 9.5, y: 12))
            p.addLine(to: CGPoint(x: 14.5, y: 14))
            p.addLine(to: CGPoint(x: 8.5, y: 24))
            p.addLine(to: CGPoint(x: 13.5, y: 27))
            p.addLine(to: CGPoint(x: 6, y: 38))
            p.addLine(to: CGPoint(x: 1, y: 34))
            p.addLine(to: CGPoint(x: 6, y: 24))
            p.addLine(to: CGPoint(x: 1, y: 21))
            p.addLine(to: CGPoint(x: 6, y: 11))
            p.addLine(to: CGPoint(x: 2, y: 8))
            p.closeSubpath()
        }
        .fill(LinearGradient(colors: [Color(hex: "#EDE6D8"), Color(hex: "#C5BA9F")], startPoint: .top, endPoint: .bottom))
        .frame(width: 15, height: 40)
        .shadow(color: .black.opacity(0.45), radius: 2, y: 2)
    }

    private func suzuBellAssembly(x: CGFloat, topY: CGFloat) -> some View {
        VStack(spacing: -2) {
            ZStack {
                Capsule().fill(Color(hex: "#9E2A22")).frame(width: 7, height: 38)
                VStack(spacing: 4.5) {
                    ForEach(0..<5, id: \.self) { _ in
                        Capsule()
                            .fill(Color(hex: "#E6DAC5").opacity(0.88))
                            .frame(width: 8, height: 3.0)
                            .rotationEffect(.degrees(-24))
                    }
                }
            }

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: "#F0CF82"), Color(hex: "#9C7534"), Color(hex: "#453013")],
                            center: UnitPoint(x: 0.36 + physics.tiltX * 0.25, y: 0.32),
                            startRadius: 2,
                            endRadius: 18
                        )
                    )
                    .frame(width: 31, height: 31)
                    .shadow(color: .black.opacity(0.70), radius: 5, y: 4)

                Capsule().fill(Color(hex: "#523815").opacity(0.85)).frame(width: 32, height: 2.8)
                Capsule().fill(Color(hex: "#1A1107")).frame(width: 2.8, height: 9.5).offset(y: 9.5)
            }
        }
        .rotationEffect(.degrees(physics.bellAngle), anchor: .top)
        .position(x: x, y: topY + 33)
        .allowsHitTesting(false)
    }

    private func chochinLanternAssembly(x: CGFloat, topY: CGFloat) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color(hex: "#181412")).frame(width: 1.8, height: 22)
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: "#140D0A")).frame(width: 20, height: 5)

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FF7838").opacity(0.46 * physics.flameFlicker),
                                Color(hex: "#EA580C").opacity(0.16 * physics.flameFlicker),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 6,
                            endRadius: 62
                        )
                    )
                    .frame(width: 124, height: 124)

                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: "#FFAE66"), Color(hex: "#D93B26"), Color(hex: "#7F1D14")],
                            center: .center,
                            startRadius: 3,
                            endRadius: 28
                        )
                    )
                    .frame(width: 40, height: 56)
                    .overlay(
                        VStack(spacing: 7.5) {
                            ForEach(0..<5, id: \.self) { _ in
                                Rectangle().fill(Color(hex: "#450A0A").opacity(0.32)).frame(height: 1)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    )
                    .shadow(color: Color(hex: "#EA580C").opacity(0.60), radius: 12)

                Text("蔵")
                    .font(.system(size: 21, weight: .bold, design: .serif))
                    .foregroundStyle(Color(hex: "#1C0B07").opacity(0.92))
                    .shadow(color: Color(hex: "#FFE099").opacity(0.38), radius: 2)
            }
            .frame(width: 44, height: 56)

            RoundedRectangle(cornerRadius: 2).fill(Color(hex: "#140D0A")).frame(width: 18, height: 5)
        }
        .rotationEffect(.degrees(physics.lanternAngle), anchor: .top)
        .position(x: x, y: topY + 44)
        .allowsHitTesting(false)
    }

    private func spiritDustMotes(w: CGFloat, h: CGFloat, time: TimeInterval) -> some View {
        Canvas { ctx, size in
            for i in 0..<18 {
                let seed = Double(i) * 1.73
                let baseX = (sin(seed * 3.1) * 0.40 + 0.5) * size.width
                let driftX = sin(time * 0.45 + seed) * 14 + Double(physics.tiltX) * 18
                let rawY = (1.0 - ((time * 0.025 + Double(i) * 0.062).truncatingRemainder(dividingBy: 1.0))) * size.height
                let alpha = (sin(time * 1.4 + seed) * 0.5 + 0.5) * 0.45
                let r: CGFloat = (i % 3 == 0) ? 2.2 : 1.3
                let rect = CGRect(x: baseX + driftX - r, y: rawY - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(Color(hex: "#FFE29A").opacity(alpha)))
            }
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
    }
}
