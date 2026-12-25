import SwiftUI
import UIKit
import CoreMotion

/// Real-time pendulum + CoreMotion tilt + fast wind-whip physics engine for the Dark Sealed-Deity Kura Vault Corridor.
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

    // 3D outward wind-billow pitch (X-axis lift in degrees) for each Shide paper strip
    @Published var shideOutwardPitch: [Double] = [0, 0, 0, 0]
    private var shideOutwardVels: [Double] = [0, 0, 0, 0]

    // Smoothed outward draft strength (0 idle, ~1.25 peeking, ~2.1 unseal gust)
    @Published var draftStrength: Double = 0
    private var targetDraft: Double = 0

    // Subtle realistic lantern flame flicker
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

    func setPeeking(_ active: Bool) {
        targetDraft = active ? 1.25 : 0.0
        if active {
            lanternVel += 34.0
            bellVel -= 42.0
            for i in 0..<4 {
                shideVels[i] += (i % 2 == 0 ? 75.0 : -82.0)
                shideOutwardVels[i] += 185.0 + Double(i) * 22.0
            }
        }
    }

    func triggerCloseRecoil() {
        targetDraft = 0.0
        lanternVel -= 48.0
        bellVel += 68.0
        shideVels = [-95.0, 110.0, -102.0, 88.0]
        shideOutwardVels = [-120.0, -138.0, -128.0, -110.0]
    }

    func triggerShockwave() {
        targetDraft = 2.1
        lanternVel += 155.0
        bellVel -= 185.0
        shideVels = [290.0, -320.0, 310.0, -275.0]
        shideOutwardVels = [360.0, 410.0, 390.0, 340.0]
    }

    func step(date: Date) {
        let now: Double = date.timeIntervalSince1970
        if lastTimestamp == 0 {
            lastTimestamp = now
            return
        }
        let dt: Double = min(0.033, max(0.004, now - lastTimestamp))
        lastTimestamp = now

        tiltX += (rawTiltX - tiltX) * 0.14
        tiltY += (rawTiltY - tiltY) * 0.14
        draftStrength += (targetDraft - draftStrength) * min(1.0, dt * 8.5)

        let draftFlicker: Double = draftStrength * sin(now * 17.3) * 0.055
        flameFlicker = 0.95 + sin(now * 3.1) * 0.035 + sin(now * 7.3 + 1.1) * 0.02 + draftFlicker

        let breeze: Double = sin(now * 1.15) * 1.8 + sin(now * 2.4 + 0.7) * 0.9
        let targetTiltDeg: Double = Double(-tiltX) * 26.0

        // 1. Heavy Red Chōchin Lantern
        let lanternDraft: Double = draftStrength * (sin(now * 5.8) * 4.5 + 3.2)
        let lanternTarget: Double = targetTiltDeg * 0.95 + breeze * 0.9 + lanternDraft
        let lanternAcc: Double = (lanternTarget - lanternAngle) * 16.0 - lanternVel * 2.3
        lanternVel += lanternAcc * dt
        lanternAngle += lanternVel * dt

        // 2. Antique Brass Suzu Shrine Bell
        let bellDraft: Double = draftStrength * (sin(now * 7.2 + 0.5) * 5.5)
        let bellTarget: Double = targetTiltDeg * 0.85 + breeze * 0.65 + bellDraft
        let bellAcc: Double = (bellTarget - bellAngle) * 24.0 - bellVel * 2.8
        bellVel += bellAcc * dt
        bellAngle += bellVel * dt

        // 3. Four Independent Origami-Folded White Paper Shide Zigzags (Faster & Stronger Whip!)
        let stiffness: [Double] = [42.0, 50.0, 46.0, 38.0]
        let dampings: [Double] = [2.4, 2.1, 2.3, 2.5]
        for i in 0..<4 {
            let idx: Double = Double(i)
            let phaseBreeze: Double = sin(now * (2.2 + idx * 0.45) + idx * 1.3) * 4.2
                + draftStrength * sin(now * (16.0 + idx * 2.7) + idx) * 13.5
            let target: Double = targetTiltDeg * 1.15 + phaseBreeze
            let acc: Double = (target - shideAngles[i]) * stiffness[i] - shideVels[i] * dampings[i]
            shideVels[i] += acc * dt
            shideAngles[i] += shideVels[i] * dt

            let idleLift: Double = 3.5 + sin(now * (2.7 + idx * 0.5) + idx) * 3.0
            let draftLift: Double = draftStrength * (36.0 + sin(now * (20.5 + idx * 3.1)) * 18.0)
            let pitchTarget: Double = idleLift + draftLift
            let pitchAcc: Double = (pitchTarget - shideOutwardPitch[i]) * 38.0 - shideOutwardVels[i] * 2.8
            shideOutwardVels[i] += pitchAcc * dt
            shideOutwardPitch[i] = max(-22.0, min(74.0, shideOutwardPitch[i] + shideOutwardVels[i] * dt))
        }
    }
}

/// Configuration for a single slender, realistic weathered Washi sealing talisman strip on the Kura vault door.
private struct WashiTalismanPieceSpec: Identifiable {
    let id: Int
    let isLeftDoorSide: Bool
    let isTornHalf: Bool
    let yRatio: CGFloat
    let baseOffsetX: CGFloat
    let width: CGFloat
    let height: CGFloat
    let baseAngle: Double
    let kanji: String
    let windPhase: Double
    let flapStrength: Double   // uneven looseness while peeking (0.75...1.45)
    let releaseDelay: Double   // uneven detachment timing on open (0.00...0.34s!)
    let flySpeedX: Double
    let flyLiftY: Double
    let flyDropY: Double
    let spinRateY: Double
    let spinRateX: Double
    let spinRateZ: Double
    let scaleBoost: CGFloat

    /// Built imperatively with explicit statements so Swift's type-checker compiles instantaneously.
    static func makeDefaultPieces() -> [WashiTalismanPieceSpec] {
        var list: [WashiTalismanPieceSpec] = []
        list.reserveCapacity(10)

        // Seal 1 (Upper seam-crossing, asymmetric 55/45 split: `蔵` | `封`) — rips immediately!
        list.append(WashiTalismanPieceSpec(
            id: 0, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.21, baseOffsetX: -16.5, width: 33.0, height: 14.5, baseAngle: -7.0,
            kanji: "蔵", windPhase: 0.3, flapStrength: 1.25, releaseDelay: 0.00,
            flySpeedX: 205.0, flyLiftY: 92.0, flyDropY: 78.0,
            spinRateY: 230.0, spinRateX: 110.0, spinRateZ: -86.0, scaleBoost: 0.95
        ))
        list.append(WashiTalismanPieceSpec(
            id: 1, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.21, baseOffsetX: 14.5, width: 29.0, height: 14.5, baseAngle: -7.0,
            kanji: "封", windPhase: 1.4, flapStrength: 1.35, releaseDelay: 0.04,
            flySpeedX: 225.0, flyLiftY: 108.0, flyDropY: 62.0,
            spinRateY: -250.0, spinRateX: -98.0, spinRateZ: 94.0, scaleBoost: 1.05
        ))

        // Seal 2 (Upper-mid seam-crossing: `封` | `印`) — left rips early, right clings slightly longer!
        list.append(WashiTalismanPieceSpec(
            id: 2, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.31, baseOffsetX: -14.0, width: 28.0, height: 13.5, baseAngle: 9.5,
            kanji: "封", windPhase: 2.1, flapStrength: 0.90, releaseDelay: 0.06,
            flySpeedX: 182.0, flyLiftY: 68.0, flyDropY: 96.0,
            spinRateY: 200.0, spinRateX: -115.0, spinRateZ: -72.0, scaleBoost: 0.84
        ))
        list.append(WashiTalismanPieceSpec(
            id: 3, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.31, baseOffsetX: 15.5, width: 31.0, height: 13.5, baseAngle: 9.5,
            kanji: "印", windPhase: 3.0, flapStrength: 1.10, releaseDelay: 0.19,
            flySpeedX: 196.0, flyLiftY: 74.0, flyDropY: 88.0,
            spinRateY: -215.0, spinRateX: 104.0, spinRateZ: 78.0, scaleBoost: 0.90
        ))

        // Seal 3 (Left door overhanging loose seal: `神守`) — very loose, whips hard & peels off fast!
        list.append(WashiTalismanPieceSpec(
            id: 4, isLeftDoorSide: true, isTornHalf: false,
            yRatio: 0.41, baseOffsetX: -22.0, width: 40.0, height: 13.0, baseAngle: 12.5,
            kanji: "神守", windPhase: 3.9, flapStrength: 1.45, releaseDelay: 0.02,
            flySpeedX: 235.0, flyLiftY: 58.0, flyDropY: 112.0,
            spinRateY: 265.0, spinRateX: 95.0, spinRateZ: -98.0, scaleBoost: 1.02
        ))

        // Seal 4 (Right door overhanging stubborn seal: `開運`) — clings noticeably longer before flying off!
        list.append(WashiTalismanPieceSpec(
            id: 5, isLeftDoorSide: false, isTornHalf: false,
            yRatio: 0.62, baseOffsetX: 22.0, width: 40.0, height: 13.0, baseAngle: -11.5,
            kanji: "開運", windPhase: 4.8, flapStrength: 1.30, releaseDelay: 0.27,
            flySpeedX: 218.0, flyLiftY: 72.0, flyDropY: 102.0,
            spinRateY: -240.0, spinRateX: -92.0, spinRateZ: 92.0, scaleBoost: 0.98
        ))

        // Seal 5 (Lower seam-crossing below handles: `鎮` | `護`) — uneven rip delay (0.12s vs 0.31s!)
        list.append(WashiTalismanPieceSpec(
            id: 6, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.71, baseOffsetX: -15.5, width: 31.0, height: 14.0, baseAngle: -5.5,
            kanji: "鎮", windPhase: 5.5, flapStrength: 1.15, releaseDelay: 0.12,
            flySpeedX: 188.0, flyLiftY: 52.0, flyDropY: 118.0,
            spinRateY: 210.0, spinRateX: 112.0, spinRateZ: -66.0, scaleBoost: 0.86
        ))
        list.append(WashiTalismanPieceSpec(
            id: 7, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.71, baseOffsetX: 14.0, width: 28.0, height: 14.0, baseAngle: -5.5,
            kanji: "護", windPhase: 6.3, flapStrength: 0.85, releaseDelay: 0.31,
            flySpeedX: 175.0, flyLiftY: 48.0, flyDropY: 110.0,
            spinRateY: -195.0, spinRateX: -102.0, spinRateZ: 68.0, scaleBoost: 0.82
        ))

        // Seal 6 (Bottom-most small weathered strip crossing seam: `禁` | `開`) — clings late (0.22s & 0.35s)
        list.append(WashiTalismanPieceSpec(
            id: 8, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.81, baseOffsetX: -13.5, width: 27.0, height: 12.5, baseAngle: 4.0,
            kanji: "禁", windPhase: 0.9, flapStrength: 1.05, releaseDelay: 0.22,
            flySpeedX: 165.0, flyLiftY: 40.0, flyDropY: 124.0,
            spinRateY: 185.0, spinRateX: 88.0, spinRateZ: -58.0, scaleBoost: 0.78
        ))
        list.append(WashiTalismanPieceSpec(
            id: 9, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.81, baseOffsetX: 14.5, width: 29.0, height: 12.5, baseAngle: 4.0,
            kanji: "開", windPhase: 2.5, flapStrength: 1.20, releaseDelay: 0.35,
            flySpeedX: 192.0, flyLiftY: 46.0, flyDropY: 116.0,
            spinRateY: -205.0, spinRateX: -94.0, spinRateZ: 72.0, scaleBoost: 0.84
        ))

        return list
    }
}

/// Precomputed transform for a single Washi talisman piece (pure math outside ViewBuilder for instant Swift compile).
private struct WashiPieceTransform {
    let posX: CGFloat
    let posY: CGFloat
    let rotX: Double
    let rotY: Double
    let rotZ: Double
    let scale: CGFloat
    let opacity: Double
    let tearReveal: CGFloat
    let lightShade: Double // dynamic shading across the sheet as it whips in 3D
    let nearCameraBlur: CGFloat // subtle depth-of-field blur as paper whooshes past lens

    static func compute(
        spec: WashiTalismanPieceSpec,
        centerX: CGFloat,
        doorTopY: CGFloat,
        doorHeight: CGFloat,
        isOpening: Bool,
        peekProgress: Double,
        draft: Double,
        elapsedSinceUnseal: Double,
        time: Double
    ) -> WashiPieceTransform {
        let dir: Double = spec.isLeftDoorSide ? -1.0 : 1.0
        let hasDetached: Bool = isOpening && (elapsedSinceUnseal >= spec.releaseDelay)
        let localElapsed: Double = max(0.0, elapsedSinceUnseal - spec.releaseDelay)
        let t: Double = hasDetached ? min(1.0, localElapsed / 0.98) : 0.0
        let easeOutT: Double = 1.0 - pow(1.0 - t, 2.0)

        // FAST, HIGH-ENERGY WIND WHIP HARMONICS (everything on the sheet whips together!)
        let whipFastA: Double = sin(time * 22.5 + spec.windPhase)
        let whipFastB: Double = sin(time * 35.0 + spec.windPhase * 1.7)
        let whipGust: Double = cos(time * 13.8 + spec.windPhase * 0.9)
        let idleBreath: Double = sin(time * 2.5 + spec.windPhase) * 2.0

        // When peeking (or during the brief pre-detach cling moment on open), whip fast & hard from the glued edge!
        let activeDraft: Double = isOpening ? max(draft, 1.75) : draft
        let whipAmplitude: Double = (36.0 + whipFastA * 19.0 + whipFastB * 9.5 + whipGust * 7.5) * spec.flapStrength
        let peekFlapMag: Double = idleBreath + activeDraft * whipAmplitude
        let peekFlapY: Double = dir * max(-10.0, min(78.0, peekFlapMag))
        let peekWhipX: Double = activeDraft * (whipFastB * 14.5 + whipGust * 6.5) * spec.flapStrength
        let peekWhipZ: Double = activeDraft * (whipFastA * 6.2) * spec.flapStrength

        // Slight tracking shift with the cracking door edge while still attached
        let doorShiftX: Double = hasDetached ? 0.0 : (dir * peekProgress * 3.0)

        // Perspective Z-approach curve: papers fly STRAIGHT TOWARD THE VIEWER'S FACE as doors pull open!
        let zApproach: Double = pow(t, 1.38)
        let swayX: Double = sin(t * 8.5 + spec.windPhase) * 22.0 * t
        // Moderate radial spread so papers stay in view while looming huge toward the camera lens
        let flyX: Double = hasDetached ? (dir * (zApproach * spec.flySpeedX * 0.62) + swayX) : 0.0
        let radialYBias: Double = Double(spec.yRatio - 0.48) * 180.0 * zApproach
        let flyY: Double = hasDetached
            ? (radialYBias - sin(t * Double.pi) * (spec.flyLiftY * 0.65) + cos(t * 10.5 + spec.windPhase) * 14.0 * t)
            : 0.0

        let rotY: Double = hasDetached
            ? (peekFlapY + t * spec.spinRateY + sin(t * 15.0 + spec.windPhase) * 32.0 * t)
            : peekFlapY
        let rotX: Double = hasDetached
            ? (peekWhipX + t * spec.spinRateX + cos(t * 13.0 + spec.windPhase) * 26.0 * t)
            : peekWhipX
        let rotZ: Double = spec.baseAngle + (hasDetached
            ? (easeOutT * spec.spinRateZ + sin(t * 11.0 + spec.windPhase) * 18.0 * t)
            : peekWhipZ)

        // Dramatic looming scale (1.0x -> ~3.6x-4.5x) as talismans rush right past the camera!
        let scale: CGFloat = 1.0 + CGFloat(zApproach) * (spec.scaleBoost * 3.15)
        let opacity: Double = t < 0.72 ? 1.0 : max(0.0, 1.0 - (t - 0.72) / 0.28)
        let tearReveal: CGFloat = CGFloat(min(1.0, hasDetached ? t * 4.0 : 0.0))
        let nearCameraBlur: CGFloat = (hasDetached && t > 0.56) ? CGFloat((t - 0.56) * 11.0) : 0.0

        // Dynamic surface shading as the sheet rotates toward/away from the corridor lantern light
        let lightShade: Double = max(-0.22, min(0.24, sin(rotY * Double.pi / 180.0) * 0.25))

        let posX: CGFloat = centerX + spec.baseOffsetX + CGFloat(doorShiftX + flyX)
        let posY: CGFloat = doorTopY + doorHeight * spec.yRatio + CGFloat(flyY)

        return WashiPieceTransform(
            posX: posX,
            posY: posY,
            rotX: rotX,
            rotY: rotY,
            rotZ: rotZ,
            scale: scale,
            opacity: opacity,
            tearReveal: tearReveal,
            lightShade: lightShade,
            nearCameraBlur: nearCameraBlur
        )
    }
}

/// Realistic weathered Washi Paper Shape with organic deckled edges & jagged center tear seam.
/// Note: No decoupled outline warp so all ink, stamps, and borders whip 100% locked to the physical sheet!
private struct WashiPaperShape: Shape {
    let isLeftDoorSide: Bool
    let isTornHalf: Bool
    var tearReveal: CGFloat

    var animatableData: CGFloat {
        get { tearReveal }
        set { tearReveal = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w: CGFloat = rect.width
        let h: CGFloat = rect.height
        let jagged: CGFloat = isTornHalf ? (0.8 + tearReveal * 2.4) : 0.0

        if isLeftDoorSide {
            p.move(to: CGPoint(x: 0.9, y: 0.3))
            p.addLine(to: CGPoint(x: w - 0.4, y: 0.0))
            if isTornHalf && tearReveal > 0.05 {
                p.addLine(to: CGPoint(x: w + jagged * 0.50, y: h * 0.22))
                p.addLine(to: CGPoint(x: w - jagged * 0.55, y: h * 0.48))
                p.addLine(to: CGPoint(x: w + jagged * 0.45, y: h * 0.74))
                p.addLine(to: CGPoint(x: w - 0.4, y: h))
            } else {
                p.addLine(to: CGPoint(x: w - 0.3, y: h))
            }
            p.addLine(to: CGPoint(x: 0.8, y: h - 0.3))
            p.addLine(to: CGPoint(x: 0.2, y: h * 0.52))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: 0.4, y: 0.0))
            p.addLine(to: CGPoint(x: w - 0.9, y: 0.3))
            p.addLine(to: CGPoint(x: w - 0.2, y: h * 0.52))
            p.addLine(to: CGPoint(x: w - 0.8, y: h - 0.3))
            p.addLine(to: CGPoint(x: 0.4, y: h))
            if isTornHalf && tearReveal > 0.05 {
                p.addLine(to: CGPoint(x: -jagged * 0.45, y: h * 0.74))
                p.addLine(to: CGPoint(x: jagged * 0.55, y: h * 0.48))
                p.addLine(to: CGPoint(x: -jagged * 0.50, y: h * 0.22))
            }
            p.closeSubpath()
        }
        return p
    }
}

/// Standalone realistic Washi talisman sheet — paper, fibers, red frame, Hanko stamp, and kanji ink
/// are all composited into ONE unified layer before 3D wind-whip rotation so everything flaps together!
private struct WashiTalismanPieceView: View {
    let spec: WashiTalismanPieceSpec
    let tf: WashiPieceTransform

    var body: some View {
        let gluedAnchor: UnitPoint = spec.isLeftDoorSide ? .leading : .trailing
        let shape = WashiPaperShape(
            isLeftDoorSide: spec.isLeftDoorSide,
            isTornHalf: spec.isTornHalf,
            tearReveal: tf.tearReveal
        )

        ZStack {
            // Aged, weathered low-light washi paper base (fits realistically into dark nocturnal corridor!)
            shape.fill(
                LinearGradient(
                    colors: [Color(hex: "#CFC0A3"), Color(hex: "#B5A282"), Color(hex: "#8E7B5E")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // Fine washi fibers, paper crease patina & muted vermilion shrine border
            Canvas { ctx, size in
                for i in 0..<5 {
                    let fy: CGFloat = size.height * CGFloat((i * 29 + spec.id * 7) % 86 + 7) / 100.0
                    let fx1: CGFloat = CGFloat((i * 17) % 38) / 100.0 * size.width
                    let fx2: CGFloat = fx1 + size.width * 0.44
                    var fp = Path()
                    fp.move(to: CGPoint(x: fx1, y: fy))
                    fp.addLine(to: CGPoint(x: fx2, y: fy + (i % 2 == 0 ? 0.6 : -0.6)))
                    ctx.stroke(fp, with: .color(Color(hex: "#6E5A3E").opacity(0.28)), lineWidth: 0.45)
                }

                let pad: CGFloat = 1.8
                var border = Path()
                if spec.isTornHalf && spec.isLeftDoorSide {
                    border.move(to: CGPoint(x: size.width, y: pad))
                    border.addLine(to: CGPoint(x: pad, y: pad))
                    border.addLine(to: CGPoint(x: pad, y: size.height - pad))
                    border.addLine(to: CGPoint(x: size.width, y: size.height - pad))
                } else if spec.isTornHalf && !spec.isLeftDoorSide {
                    border.move(to: CGPoint(x: 0, y: pad))
                    border.addLine(to: CGPoint(x: size.width - pad, y: pad))
                    border.addLine(to: CGPoint(x: size.width - pad, y: size.height - pad))
                    border.addLine(to: CGPoint(x: 0, y: size.height - pad))
                } else {
                    border.addRect(CGRect(x: pad, y: pad, width: size.width - pad * 2, height: size.height - pad * 2))
                }
                ctx.stroke(border, with: .color(Color(hex: "#8A241C").opacity(0.68)), lineWidth: 0.65)
            }
            .clipShape(shape)

            // Ink calligraphy + miniature vermilion Hanko seal (locked inside same ZStack so it whips 100% with the sheet!)
            HStack(spacing: 1.5) {
                if spec.isLeftDoorSide {
                    miniHankoStamp().padding(.leading, 3.2)
                    Spacer(minLength: 1)
                    Text(spec.kanji)
                        .font(.system(size: spec.kanji.count > 1 ? 7.5 : 9.0, weight: .black, design: .serif))
                        .foregroundStyle(Color(hex: "#19120D").opacity(0.88))
                        .padding(.trailing, spec.isTornHalf ? 2.5 : 3.5)
                } else {
                    Text(spec.kanji)
                        .font(.system(size: spec.kanji.count > 1 ? 7.5 : 9.0, weight: .black, design: .serif))
                        .foregroundStyle(Color(hex: "#19120D").opacity(0.88))
                        .padding(.leading, spec.isTornHalf ? 2.5 : 3.5)
                    Spacer(minLength: 1)
                    miniHankoStamp().padding(.trailing, 3.2)
                }
            }

            // Live 3D specular/shadow shading overlay as the paper sheet whips toward/away from the corridor light!
            shape.fill(
                tf.lightShade >= 0
                    ? Color(hex: "#FFE5B4").opacity(tf.lightShade)
                    : Color.black.opacity(-tf.lightShade)
            )
        }
        .frame(width: spec.width, height: spec.height)
        .overlay(shape.stroke(Color(hex: "#3E2C1B").opacity(0.45), lineWidth: 0.5))
        .compositingGroup()
        .shadow(
            color: .black.opacity(0.72),
            radius: 2.0 + CGFloat(abs(tf.rotY)) * 0.05,
            x: CGFloat(spec.isLeftDoorSide ? -1.0 : 1.0) * CGFloat(abs(tf.rotY)) * 0.06,
            y: 1.8 + CGFloat(abs(tf.rotY)) * 0.04
        )
        .scaleEffect(tf.scale)
        .rotation3DEffect(.degrees(tf.rotY), axis: (x: 0, y: 1, z: 0), anchor: gluedAnchor, perspective: 0.40)
        .rotation3DEffect(.degrees(tf.rotX), axis: (x: 1, y: 0, z: 0), anchor: gluedAnchor, perspective: 0.40)
        .rotationEffect(.degrees(tf.rotZ), anchor: gluedAnchor)
        .blur(radius: tf.nearCameraBlur)
        .position(x: tf.posX, y: tf.posY)
        .opacity(tf.opacity)
    }

    private func miniHankoStamp() -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 0.8)
                .stroke(Color(hex: "#8F221A").opacity(0.82), lineWidth: 0.7)
                .frame(width: 6.0, height: 6.0)
            Text("印")
                .font(.system(size: 4.2, weight: .bold, design: .serif))
                .foregroundStyle(Color(hex: "#8F221A").opacity(0.82))
        }
    }
}

/// 100% Pure SwiftUI Craft: Dark Midnight 1-Point Perspective Corridor Leading to the Sealed Kura Vault
/// Zero AI images — chiaroscuro candlelit corridor, deep dark nocturnal sanctuary behind the peeking door,
/// real CoreMotion pendulum + fast wind-whip physics, smaller realistic weathered washi talismans whose
/// entire ink+paper sheets whip rapidly in the escaping draft and detach unevenly on open.
struct SplashView: View {
    @EnvironmentObject private var store: KuraStore
    var onFinished: () -> Void

    @StateObject private var physics = KuraVaultPhysicsEngine()

    @State private var isReady: Bool = false
    @State private var isOpening: Bool = false
    @State private var isPressing: Bool = false
    @State private var isPeeking: Bool = false
    @State private var peekProgress: Double = 0.0
    @State private var peekWorkItem: DispatchWorkItem? = nil
    @State private var pressStartPoint: CGPoint = .zero

    @State private var doorOpenAngle: Double = 0.0
    @State private var cameraZoom: CGFloat = 1.0
    @State private var exitDarkVeilOpacity: Double = 0.0
    @State private var sceneOpacity: Double = 1.0
    @State private var unsealStartTime: TimeInterval? = nil
    @State private var ctaBreathe: Bool = false

    private let talismanPieces: [WashiTalismanPieceSpec] = WashiTalismanPieceSpec.makeDefaultPieces()

    var body: some View {
        GeometryReader { geo in
            let w: CGFloat = geo.size.width
            let h: CGFloat = geo.size.height

            let doorAreaWidth: CGFloat = min(w * 0.50, 224.0)
            let doorAreaHeight: CGFloat = min(h * 0.41, 360.0)
            let halfDoorW: CGFloat = doorAreaWidth / 2.0
            let doorTopY: CGFloat = h * 0.285
            let doorBottomY: CGFloat = doorTopY + doorAreaHeight
            let doorLeftX: CGFloat = (w - doorAreaWidth) / 2.0
            let doorRightX: CGFloat = doorLeftX + doorAreaWidth

            TimelineView(.animation) { timeline in
                let now: Double = timeline.date.timeIntervalSince1970
                let _ = updatePhysics(timeline.date)
                let elapsedSinceUnseal: Double = unsealStartTime.map { max(0.0, now - $0) } ?? 0.0
                let blowProgress: Double = min(1.0, elapsedSinceUnseal / 1.15)

                ZStack {
                    // 0. Deepest Sumi-Obsidian Void
                    Color(hex: "#030305").ignoresSafeArea()

                    // 1. Deep Nocturnal Sealed Interior Behind the Vault Doors (Dark & Mysterious when peeking!)
                    ZStack {
                        LinearGradient(
                            colors: [
                                Color(hex: "#04050A"),
                                Color(hex: "#090B14"),
                                Color(hex: "#050509"),
                                Color(hex: "#020203")
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        // Whisper-subtle cold moonlight mist deep inside the dark sanctuary
                        RadialGradient(
                            colors: [
                                Color(hex: "#2C354D").opacity(0.32 + peekProgress * 0.22),
                                Color(hex: "#141826").opacity(0.24),
                                Color.clear
                            ],
                            center: UnitPoint(x: 0.5, y: 0.42),
                            startRadius: 4,
                            endRadius: doorAreaWidth * 0.68
                        )
                    }
                    .frame(width: doorAreaWidth + 12, height: doorAreaHeight + 12)
                    .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)

                    // 2. Full 1-Point Perspective Corridor Scene (Re-lit Chiaroscuro: Cool Midnight Shadows + Warm Candlelight!)
                    ZStack {
                        perspectiveCorridorArchitecture(
                            w: w,
                            h: h,
                            doorLeftX: doorLeftX,
                            doorRightX: doorRightX,
                            doorTopY: doorTopY,
                            doorBottomY: doorBottomY,
                            flicker: physics.flameFlicker,
                            peekDraft: peekProgress
                        )

                        vaultDoorFrame(w: w, doorW: doorAreaWidth, doorH: doorAreaHeight, topY: doorTopY)

                        // 3. Heavy Dark Cedar Double Vault Doors (Pull OPEN TOWARD VIEWER in 3D!)
                        HStack(spacing: 0) {
                            vaultDoorLeaf(isLeft: true, width: halfDoorW, height: doorAreaHeight)
                                .rotation3DEffect(
                                    .degrees(-doorOpenAngle),
                                    axis: (x: 0, y: 1, z: 0),
                                    anchor: .leading,
                                    anchorZ: 0,
                                    perspective: 0.46
                                )

                            vaultDoorLeaf(isLeft: false, width: halfDoorW, height: doorAreaHeight)
                                .rotation3DEffect(
                                    .degrees(doorOpenAngle),
                                    axis: (x: 0, y: 1, z: 0),
                                    anchor: .trailing,
                                    anchorZ: 0,
                                    perspective: 0.46
                                )
                        }
                        .frame(width: doorAreaWidth, height: doorAreaHeight)
                        .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)

                        // 3b. Subtle Nocturnal Mist Draft Seam (Dark interior with whisper of cool moonlit haze, NO blinding glare!)
                        ZStack {
                            Rectangle()
                                .fill(Color.black.opacity(0.88))
                                .frame(width: 2.0, height: doorAreaHeight - 2)

                            if peekProgress > 0.02 {
                                Rectangle()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color.clear,
                                                Color(hex: "#6B7C9E").opacity(0.16 * peekProgress),
                                                Color(hex: "#4A5875").opacity(0.10 * peekProgress),
                                                Color.clear
                                            ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .frame(width: 14 + CGFloat(peekProgress) * 18, height: doorAreaHeight - 8)
                                    .blur(radius: 10)
                            }
                        }
                        .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)
                        .opacity(doorOpenAngle > 22 ? 0 : 1)
                        .allowsHitTesting(false)

                        // 4. Multi-Layer Slender Realistic Washi Talismans (6 Seals / 10 Uneven Pieces!)
                        multiTalismanLayer(
                            centerX: w / 2,
                            doorTopY: doorTopY,
                            doorHeight: doorAreaHeight,
                            elapsedSinceUnseal: elapsedSinceUnseal,
                            time: now
                        )

                        // 4b. Swirling Torn Washi Scraps on Unseal
                        if blowProgress > 0.01 {
                            flyingPaperFragments(
                                centerX: w / 2,
                                centerY: doorTopY + doorAreaHeight * 0.48,
                                blowProgress: blowProgress
                            )
                        }

                        // 5. Overhead Shimenawa Straw Rope + Pine Sprigs + 4 Origami Physics Shide Zigzags
                        shimenawaAssembly(w: w, doorW: doorAreaWidth, y: doorTopY - 22)

                        // 6. Antique Brass Suzu Shrine Bell + Red-White Cord
                        suzuBellAssembly(x: w / 2, topY: doorTopY - 56)

                        // 7. Glowing Red Chōchin Lantern (`蔵`) on Left Arch
                        chochinLanternAssembly(x: doorLeftX + 10, topY: doorTopY - 32)

                        // 8. Four Wall-Mounted Japanese Andon Sconces (True Physical Light Sources!)
                        corridorWallSconces(
                            w: w,
                            h: h,
                            doorLeftX: doorLeftX,
                            doorRightX: doorRightX,
                            doorTopY: doorTopY,
                            doorBottomY: doorBottomY,
                            flicker: physics.flameFlicker
                        )

                        // 9. Floating Dust Motes (warm amber near sconces, cool silver-mist near dark door draft)
                        spiritDustMotes(w: w, h: h, time: now, draftBoost: physics.draftStrength)

                        // 10. Cinematic Chiaroscuro Depth Vignette
                        RadialGradient(
                            colors: [
                                Color.clear,
                                Color(hex: "#040407").opacity(0.32),
                                Color(hex: "#020204").opacity(0.82)
                            ],
                            center: UnitPoint(x: 0.5 + physics.tiltX * 0.04, y: 0.46),
                            startRadius: w * 0.25,
                            endRadius: h * 0.62
                        )
                        .allowsHitTesting(false)
                    }
                    .scaleEffect(cameraZoom, anchor: UnitPoint(x: 0.5, y: 0.49))
                    .offset(x: physics.tiltX * -8, y: physics.tiltY * -5)

                    // 11. Deep Obsidian Atmospheric Veil on Surge Entry (matches dark interior!)
                    RadialGradient(
                        colors: [
                            Color(hex: "#0A0B12").opacity(0.95),
                            Color(hex: "#030305")
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: h * 0.72
                    )
                    .ignoresSafeArea()
                    .opacity(exitDarkVeilOpacity)
                    .allowsHitTesting(false)

                    // 12. Minimalist Bottom Prompt
                    VStack(spacing: 8) {
                        Spacer()
                        if isReady && !isOpening {
                            VStack(spacing: 6) {
                                Text(
                                    isPeeking
                                        ? (store.isThai ? "ปล่อยเพื่อปิด • ปัดขึ้นเพื่อเปิดเข้าคลัง" : "Release to close • Swipe up to enter")
                                        : (store.isThai ? "แตะเพื่อเปิดประตูคลัง • กดค้างเพื่อแง้มดู" : "Tap to unseal vault • Hold to peek")
                                )
                                .font(store.appFont(size: 13, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(Color(hex: "#E8D9BE"))
                                .shadow(color: Color.black.opacity(0.85), radius: 8)
                                .opacity(isPeeking ? 0.94 : (ctaBreathe ? 0.90 : 0.42))
                                .animation(.easeInOut(duration: 0.2), value: isPeeking)

                                if let newVer = store.availableAppUpdateVersion {
                                    Text(store.isThai ? "มีอัปเดต v\(newVer) บน SideStore" : "v\(newVer) update on SideStore")
                                        .font(store.appFont(size: 11, weight: .medium))
                                        .foregroundStyle(Color(hex: "#F0D5A0").opacity(0.86))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 4)
                                        .background(Color(hex: "#18110B").opacity(0.82), in: Capsule())
                                        .overlay(Capsule().stroke(Color(hex: "#C2843E").opacity(0.35), lineWidth: 0.8))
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
                        .onChanged { value in
                            guard isReady && !isOpening else { return }
                            if !isPressing {
                                isPressing = true
                                pressStartPoint = value.location
                                let work = DispatchWorkItem {
                                    guard isPressing && !isOpening else { return }
                                    beginDoorPeek()
                                }
                                peekWorkItem = work
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: work)
                            } else if isPeeking {
                                let dy = pressStartPoint.y - value.location.y
                                if dy > 52 {
                                    peekWorkItem?.cancel()
                                    peekWorkItem = nil
                                    isPressing = false
                                    isPeeking = false
                                    openVaultWithMomentum()
                                }
                            }
                        }
                        .onEnded { _ in
                            guard isReady && !isOpening else { return }
                            peekWorkItem?.cancel()
                            peekWorkItem = nil
                            let wasPeeking = isPeeking
                            isPressing = false

                            if wasPeeking {
                                endDoorPeek()
                            } else {
                                openVaultWithMomentum()
                            }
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
            peekWorkItem?.cancel()
            physics.stop()
        }
    }

    private func updatePhysics(_ date: Date) {
        DispatchQueue.main.async {
            physics.step(date: date)
        }
    }

    // MARK: - Press-and-Hold Dark Peek-Ajar Gimmick

    private func beginDoorPeek() {
        guard !isOpening && !isPeeking else { return }
        isPeeking = true
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.85)
        physics.setPeeking(true)

        withAnimation(.timingCurve(0.24, 0.85, 0.30, 1.0, duration: 0.42)) {
            doorOpenAngle = 16.0
            peekProgress = 1.0
            cameraZoom = 1.08
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard isPeeking && !isOpening else { return }
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.45)
        }
    }

    private func endDoorPeek() {
        guard isPeeking && !isOpening else { return }
        isPeeking = false
        physics.setPeeking(false)

        withAnimation(.timingCurve(0.32, 0.0, 0.22, 1.0, duration: 0.34)) {
            doorOpenAngle = 0.0
            peekProgress = 0.0
            cameraZoom = 1.0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            guard !isOpening && !isPeeking else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.68)
            physics.triggerCloseRecoil()
        }
    }

    // MARK: - Unseal + Uneven Multi-Paper Blow-Out + Outward 3D Door Swing + High-Momentum Corridor Surge

    private func openVaultWithMomentum() {
        guard !isOpening else { return }
        isOpening = true
        isPeeking = false
        unsealStartTime = Date().timeIntervalSince1970

        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        physics.triggerShockwave()

        withAnimation(.easeOut(duration: 0.20)) {
            peekProgress = 0.0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.timingCurve(0.22, 0.85, 0.26, 1.0, duration: 0.96)) {
                doorOpenAngle = 84.0
            }
            withAnimation(.timingCurve(0.46, 0.04, 0.22, 1.0, duration: 1.06)) {
                cameraZoom = 3.15
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.68) {
            withAnimation(.easeIn(duration: 0.36)) {
                exitDarkVeilOpacity = 0.92
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.02) {
            withAnimation(.easeOut(duration: 0.30)) {
                sceneOpacity = 0.0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.32) {
            physics.stop()
            onFinished()
        }
    }

    // MARK: - Multi-Layer Slender Realistic Washi Talismans

    private func multiTalismanLayer(
        centerX: CGFloat,
        doorTopY: CGFloat,
        doorHeight: CGFloat,
        elapsedSinceUnseal: Double,
        time: Double
    ) -> some View {
        ZStack {
            ForEach(talismanPieces) { spec in
                let tf = WashiPieceTransform.compute(
                    spec: spec,
                    centerX: centerX,
                    doorTopY: doorTopY,
                    doorHeight: doorHeight,
                    isOpening: isOpening,
                    peekProgress: peekProgress,
                    draft: physics.draftStrength,
                    elapsedSinceUnseal: elapsedSinceUnseal,
                    time: time
                )
                WashiTalismanPieceView(spec: spec, tf: tf)
            }
        }
        .allowsHitTesting(false)
    }

    /// Torn weathered washi confetti specks swirling outward on unseal
    private func flyingPaperFragments(centerX: CGFloat, centerY: CGFloat, blowProgress: Double) -> some View {
        let t: Double = blowProgress
        let opacity: Double = t < 0.62 ? 1.0 : max(0.0, 1.0 - (t - 0.62) / 0.38)

        return ZStack {
            ForEach(0..<12, id: \.self) { i in
                let side: Double = (i % 2 == 0) ? -1.0 : 1.0
                let seed: Double = Double(i) * 1.47 + 0.6
                let speedX: Double = 85.0 + Double((i * 31) % 120)
                let liftY: Double = 46.0 + Double((i * 23) % 72)
                let startYOffset: CGFloat = CGFloat(((i % 5) - 2) * 34)
                let fx: Double = side * (t * speedX + sin(t * 11.0 + seed) * 22.0 * t)
                let fy: Double = -sin(t * Double.pi) * liftY + t * t * (78.0 + Double(i) * 7.0)
                let isRedSealBit: Bool = (i % 4 == 0)

                RoundedRectangle(cornerRadius: 0.8)
                    .fill(isRedSealBit ? Color(hex: "#9E2E24") : Color(hex: "#CBBBA0"))
                    .frame(width: isRedSealBit ? 3.2 : 5.4, height: isRedSealBit ? 2.6 : 3.2)
                    .scaleEffect(1.0 + CGFloat(pow(t, 1.35)) * 2.65)
                    .rotation3DEffect(.degrees(t * (280.0 + Double(i) * 48.0)), axis: (x: 0.6, y: 1.0, z: 0.35))
                    .offset(x: CGFloat(fx), y: startYOffset + CGFloat(fy))
                    .opacity(opacity * 0.85)
            }
        }
        .position(x: centerX, y: centerY)
        .allowsHitTesting(false)
    }

    // MARK: - Re-Lit Chiaroscuro 1-Point Perspective Corridor Architecture

    private func perspectiveCorridorArchitecture(
        w: CGFloat,
        h: CGFloat,
        doorLeftX: CGFloat,
        doorRightX: CGFloat,
        doorTopY: CGFloat,
        doorBottomY: CGFloat,
        flicker: Double,
        peekDraft: Double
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

                // 1. CEILING (deep charcoal-cypress timber fading into cool nocturnal dark)
                var ceilPath = Path()
                ceilPath.move(to: tl); ceilPath.addLine(to: tr); ceilPath.addLine(to: itr); ceilPath.addLine(to: itl); ceilPath.closeSubpath()
                ctx.fill(ceilPath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#040406"), Color(hex: "#110C09")]),
                    startPoint: CGPoint(x: size.width / 2, y: 0),
                    endPoint: CGPoint(x: size.width / 2, y: frameTop)
                ))

                for i in 0...8 {
                    let t = CGFloat(i) / 8.0
                    var p = Path()
                    p.move(to: CGPoint(x: t * size.width, y: 0))
                    p.addLine(to: CGPoint(x: frameLeft + t * (frameRight - frameLeft), y: frameTop))
                    ctx.stroke(p, with: .color(Color(hex: "#1C130E").opacity(0.70)), lineWidth: 5)
                    ctx.stroke(p, with: .color(Color.black.opacity(0.90)), lineWidth: 1.4)
                }
                for d in [0.22, 0.54, 0.80] as [CGFloat] {
                    let y = d * frameTop
                    let lx = d * frameLeft
                    let rx = size.width - d * (size.width - frameRight)
                    var cb = Path()
                    cb.move(to: CGPoint(x: lx, y: y))
                    cb.addLine(to: CGPoint(x: rx, y: y))
                    ctx.stroke(cb, with: .color(Color(hex: "#140D09")), lineWidth: (1.2 - d * 0.6) * 14)
                    ctx.stroke(cb, with: .color(Color(hex: "#6B4628").opacity(0.20 * flicker)), lineWidth: 0.9)
                }

                // 2. LEFT & RIGHT ANGLED CORRIDOR WALLS (rich dark plaster + aged cypress, illuminated by sconces)
                var leftWall = Path()
                leftWall.move(to: tl); leftWall.addLine(to: itl); leftWall.addLine(to: ibl); leftWall.addLine(to: bl); leftWall.closeSubpath()
                ctx.fill(leftWall, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#070608"), Color(hex: "#140E0B"), Color(hex: "#1B130D")]),
                    startPoint: CGPoint(x: 0, y: size.height * 0.5),
                    endPoint: CGPoint(x: frameLeft, y: size.height * 0.5)
                ))

                var rightWall = Path()
                rightWall.move(to: tr); rightWall.addLine(to: itr); rightWall.addLine(to: ibr); rightWall.addLine(to: br); rightWall.closeSubpath()
                ctx.fill(rightWall, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#070608"), Color(hex: "#140E0B"), Color(hex: "#1B130D")]),
                    startPoint: CGPoint(x: size.width, y: size.height * 0.5),
                    endPoint: CGPoint(x: frameRight, y: size.height * 0.5)
                ))

                for isLeft in [true, false] {
                    let nearTop = isLeft ? tl : tr
                    let nearBot = isLeft ? bl : br
                    let farTop = isLeft ? itl : itr
                    let farBot = isLeft ? ibl : ibr

                    let railNearY = nearTop.y + (nearBot.y - nearTop.y) * 0.58
                    let railFarY = farTop.y + (farBot.y - farTop.y) * 0.58
                    var rail = Path()
                    rail.move(to: CGPoint(x: nearTop.x, y: railNearY))
                    rail.addLine(to: CGPoint(x: farTop.x, y: railFarY))
                    ctx.stroke(rail, with: .color(Color(hex: "#0A0705")), lineWidth: 5)
                    ctx.stroke(rail, with: .color(Color(hex: "#8A5B32").opacity(0.24 * flicker)), lineWidth: 0.9)

                    for d in [0.22, 0.54, 0.80] as [CGFloat] {
                        let px = nearTop.x + (farTop.x - nearTop.x) * d
                        let pyTop = nearTop.y + (farTop.y - nearTop.y) * d
                        let pyBot = nearBot.y + (farBot.y - nearBot.y) * d
                        let postW = max(3, (1.15 - d * 0.65) * 12)
                        var post = Path()
                        post.move(to: CGPoint(x: px, y: pyTop))
                        post.addLine(to: CGPoint(x: px, y: pyBot))
                        ctx.stroke(post, with: .color(Color(hex: "#0E0906")), lineWidth: postW)
                        let edgeX = px + (isLeft ? postW * 0.45 : -postW * 0.45)
                        var hl = Path()
                        hl.move(to: CGPoint(x: edgeX, y: pyTop))
                        hl.addLine(to: CGPoint(x: edgeX, y: pyBot))
                        ctx.stroke(hl, with: .color(Color(hex: "#CC8A48").opacity(0.28 * flicker)), lineWidth: 1.0)
                    }

                    var seamBot = Path()
                    seamBot.move(to: nearBot); seamBot.addLine(to: farBot)
                    ctx.stroke(seamBot, with: .color(.black.opacity(0.88)), lineWidth: 4.5)
                    var seamTop = Path()
                    seamTop.move(to: nearTop); seamTop.addLine(to: farTop)
                    ctx.stroke(seamTop, with: .color(.black.opacity(0.82)), lineWidth: 4.0)
                }

                // 3. POLISHED DARK CYPRESS FLOORBOARDS (subtle cool-night center sheen + warm sconce pools)
                var floorPath = Path()
                floorPath.move(to: ibl); floorPath.addLine(to: ibr); floorPath.addLine(to: br); floorPath.addLine(to: bl); floorPath.closeSubpath()
                ctx.fill(floorPath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#16110E"), Color(hex: "#0D0907"), Color(hex: "#040304")]),
                    startPoint: CGPoint(x: size.width / 2, y: frameBottom),
                    endPoint: CGPoint(x: size.width / 2, y: size.height)
                ))

                let planks = 9
                for i in 0...planks {
                    let t = CGFloat(i) / CGFloat(planks)
                    let topX = frameLeft + t * (frameRight - frameLeft)
                    let botX = (t - 0.5) * size.width * 1.45 + size.width * 0.5
                    var p = Path()
                    p.move(to: CGPoint(x: topX, y: frameBottom))
                    p.addLine(to: CGPoint(x: botX, y: size.height))
                    ctx.stroke(p, with: .color(.black.opacity(0.78)), lineWidth: 1.8)
                    var sheen = Path()
                    sheen.move(to: CGPoint(x: topX + 1.2, y: frameBottom))
                    sheen.addLine(to: CGPoint(x: botX + 1.8, y: size.height))
                    ctx.stroke(sheen, with: .color(Color(hex: "#8A6542").opacity(0.14)), lineWidth: 0.85)
                }

                for fStep in [0.06, 0.16, 0.30, 0.49, 0.72] as [CGFloat] {
                    let y = frameBottom + fStep * (size.height - frameBottom)
                    let lx = frameLeft * (1.0 - fStep)
                    let rx = frameRight + (size.width - frameRight) * fStep
                    var hp = Path()
                    hp.move(to: CGPoint(x: lx, y: y))
                    hp.addLine(to: CGPoint(x: rx, y: y))
                    ctx.stroke(hp, with: .color(.black.opacity(0.52)), lineWidth: 1.2)
                }

                // Subtle cool-shadow threshold seam (dark nocturnal interior, no bright yellow bar)
                var thresh = Path()
                thresh.move(to: CGPoint(x: frameLeft + 8, y: frameBottom))
                thresh.addLine(to: CGPoint(x: frameRight - 8, y: frameBottom))
                ctx.stroke(thresh, with: .color(Color(hex: "#586888").opacity(0.14 + peekDraft * 0.18)), lineWidth: 1.8)
            }

            // Whisper-subtle cool nocturnal mist reflection on dark floorboards when peeking ajar
            if peekDraft > 0.02 {
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#586B8F").opacity(0.14 * peekDraft),
                                Color(hex: "#252E42").opacity(0.06 * peekDraft),
                                Color.clear
                            ],
                            center: .top,
                            startRadius: 4,
                            endRadius: w * 0.42
                        )
                    )
                    .frame(width: w * 0.46, height: max(150, (h - frameBottom) * 0.72))
                    .position(x: w / 2, y: frameBottom + (h - frameBottom) * 0.32)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: w, height: h)
    }

    // MARK: - 4 Wall-Mounted Japanese Andon Sconces (Primary Warm Candlelight Sources)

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

        let tiers: [(depth: CGFloat, scale: CGFloat, glowRadius: CGFloat)] = [
            (0.28, 1.05, 132),
            (0.68, 0.66, 84)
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

                wallSconceUnit(isLeft: true, scale: tier.scale, glowRadius: tier.glowRadius, flicker: flicker)
                    .position(x: leftX + 6 * tier.scale, y: sconceY)

                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FFB65C").opacity(0.32 * flicker),
                                Color(hex: "#D9661E").opacity(0.11 * flicker),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: tier.glowRadius * 0.62
                        )
                    )
                    .frame(width: tier.glowRadius * 1.25, height: tier.glowRadius * 0.38)
                    .position(x: leftX + 38 * tier.scale, y: floorReflectY)
                    .allowsHitTesting(false)

                wallSconceUnit(isLeft: false, scale: tier.scale, glowRadius: tier.glowRadius, flicker: flicker)
                    .position(x: rightX - 6 * tier.scale, y: sconceY)

                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FFB65C").opacity(0.32 * flicker),
                                Color(hex: "#D9661E").opacity(0.11 * flicker),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: tier.glowRadius * 0.62
                        )
                    )
                    .frame(width: tier.glowRadius * 1.25, height: tier.glowRadius * 0.38)
                    .position(x: rightX - 38 * tier.scale, y: floorReflectY)
                    .allowsHitTesting(false)
            }
        }
        .allowsHitTesting(false)
    }

    private func wallSconceUnit(isLeft: Bool, scale: CGFloat, glowRadius: CGFloat, flicker: Double) -> some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(hex: "#FFBE66").opacity(0.42 * flicker),
                            Color(hex: "#D45D1A").opacity(0.18 * flicker),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: glowRadius
                    )
                )
                .frame(width: glowRadius * 2, height: glowRadius * 2)

            ZStack {
                RoundedRectangle(cornerRadius: 3 * scale, style: .continuous)
                    .fill(Color(hex: "#140C08"))
                    .frame(width: 24 * scale, height: 42 * scale)
                    .shadow(color: .black.opacity(0.82), radius: 5, y: 4)

                RoundedRectangle(cornerRadius: 2 * scale, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FFF5D6"),
                                Color(hex: "#FFBA5C"),
                                Color(hex: "#D46A22")
                            ],
                            center: .center,
                            startRadius: 1,
                            endRadius: 20 * scale
                        )
                    )
                    .frame(width: 17 * scale, height: 32 * scale)
                    .opacity(0.92 * flicker)

                VStack(spacing: 9 * scale) {
                    Rectangle().fill(Color(hex: "#21130B").opacity(0.78)).frame(width: 17 * scale, height: 1.2 * scale)
                    Rectangle().fill(Color(hex: "#21130B").opacity(0.78)).frame(width: 17 * scale, height: 1.2 * scale)
                }

                VStack {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: "#0C0705")).frame(width: 28 * scale, height: 4.5 * scale)
                    Spacer()
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: "#0C0705")).frame(width: 26 * scale, height: 4 * scale)
                }
                .frame(height: 46 * scale)
            }
            .rotation3DEffect(.degrees(isLeft ? 36 : -36), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        }
    }

    // MARK: - Door Frame & Cedar Vault Doors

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
                            colors: [Color(hex: "#20140D"), Color(hex: "#0E0906"), Color(hex: "#060403")],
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
                        colors: [Color(hex: "#24160E"), Color(hex: "#0D0805")],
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
            // Deep aged smoked-cedar wood (Yakisugi) with realistic lighting gradient
            LinearGradient(
                colors: isLeft
                    ? [Color(hex: "#19100B"), Color(hex: "#24170F"), Color(hex: "#150D09")]
                    : [Color(hex: "#150D09"), Color(hex: "#1E130D"), Color(hex: "#110B07")],
                startPoint: .leading,
                endPoint: .trailing
            )

            Canvas { ctx, size in
                let plankCount = 4
                for i in 1..<plankCount {
                    let x = size.width * CGFloat(i) / CGFloat(plankCount)
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(p, with: .color(.black.opacity(0.62)), lineWidth: 1.4)
                    var hl = Path()
                    hl.move(to: CGPoint(x: x + 1.2, y: 0)); hl.addLine(to: CGPoint(x: x + 1.2, y: size.height))
                    ctx.stroke(hl, with: .color(Color(hex: "#6E4A2C").opacity(0.16)), lineWidth: 0.8)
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
                    ctx.stroke(gp, with: .color(.black.opacity(0.16)), lineWidth: 0.9)
                }

                let strapYs: [CGFloat] = [size.height * 0.14, size.height * 0.84]
                let strapW = size.width * 0.44
                let strapH: CGFloat = 15
                for sy in strapYs {
                    let sx = isLeft ? 0 : (size.width - strapW)
                    let rect = CGRect(x: sx, y: sy - strapH / 2, width: strapW, height: strapH)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 2.5), with: .color(Color(hex: "#0F0D0D")))
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: 2.5), with: .color(Color(hex: "#4C3A2B").opacity(0.45)), lineWidth: 0.8)
                    for r in 0..<3 {
                        let rx = sx + 8 + CGFloat(r) * (strapW - 18) / 2.0
                        let dot = CGRect(x: rx - 1.8, y: sy - 1.8, width: 3.6, height: 3.6)
                        ctx.fill(Path(ellipseIn: dot), with: .color(Color(hex: "#3A302A")))
                    }
                }

                let frameRect = CGRect(x: 0.5, y: 0.5, width: size.width - 1, height: size.height - 1)
                ctx.stroke(Path(frameRect), with: .color(Color(hex: "#070504")), lineWidth: 2.2)
            }

            // Live moving warm vermilion-amber light cast by swinging Chōchin lantern onto left door
            if isLeft {
                RadialGradient(
                    colors: [
                        Color(hex: "#FF6A2B").opacity(0.32 * physics.flameFlicker),
                        Color(hex: "#D9661E").opacity(0.12 * physics.flameFlicker),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.22 + CGFloat(physics.lanternAngle) * 0.008, y: 0.16),
                    startRadius: 6,
                    endRadius: width * 1.55
                )
                .allowsHitTesting(false)
            }

            let handleOffsetX: CGFloat = isLeft ? (width / 2 - 19) : -(width / 2 - 19)
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#A87E3C"), Color(hex: "#543B19"), Color(hex: "#291C0B")],
                            startPoint: UnitPoint(x: 0.2 + physics.tiltX * 0.3, y: 0.1),
                            endPoint: UnitPoint(x: 0.8 + physics.tiltX * 0.3, y: 0.9)
                        )
                    )
                    .frame(width: 25, height: 25)
                    .overlay(Circle().stroke(Color(hex: "#D4AC63").opacity(0.45), lineWidth: 0.85))
                    .shadow(color: .black.opacity(0.72), radius: 3, y: 2)

                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [Color(hex: "#DFC27A"), Color(hex: "#6B4E21")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2.4
                    )
                    .frame(width: 12.5, height: 12.5)
                    .offset(y: 6)
            }
            .offset(x: handleOffsetX, y: 10)
        }
        .frame(width: width, height: height)
        .clipped()
    }

    // MARK: - Overhead Shimenawa Straw Rope + 4 Origami-Folded 3D Wind-Billow Shide Papers

    private func shimenawaAssembly(w: CGFloat, doorW: CGFloat, y: CGFloat) -> some View {
        let ropeSpan = min(w - 40, doorW + 56)
        let shideOffsets: [CGFloat] = [-0.34, -0.14, 0.14, 0.34]

        return ZStack {
            ForEach(0..<4, id: \.self) { idx in
                let sx = shideOffsets[idx] * ropeSpan
                shidePaperView()
                    .rotation3DEffect(
                        .degrees(physics.shideOutwardPitch[idx]),
                        axis: (x: 1, y: 0.15 * (idx < 2 ? -1 : 1), z: 0),
                        anchor: .top,
                        perspective: 0.52
                    )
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
                ctx.stroke(shadowPath, with: .color(.black.opacity(0.72)), style: StrokeStyle(lineWidth: 15, lineCap: .round))

                var ropePath = Path()
                ropePath.move(to: start)
                ropePath.addQuadCurve(to: end, control: ctrl)
                ctx.stroke(ropePath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#4C381C"), Color(hex: "#9E7E46"), Color(hex: "#4C381C")]),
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
                    ctx.stroke(twist, with: .color(Color(hex: "#26190B").opacity(0.72)), lineWidth: 1.6)
                }

                for side in [-1.0, 1.0] {
                    let base = CGPoint(x: size.width / 2 + CGFloat(side) * (size.width * 0.22), y: 18)
                    for k in -2...2 {
                        var needle = Path()
                        needle.move(to: base)
                        needle.addLine(to: CGPoint(x: base.x + CGFloat(k) * 6 + CGFloat(side) * 5, y: base.y - 14 - abs(CGFloat(k)) * 2))
                        ctx.stroke(needle, with: .color(Color(hex: "#193120").opacity(0.88)), lineWidth: 1.8)
                    }
                }
            }
            .frame(width: ropeSpan, height: 46)
        }
        .position(x: w / 2, y: y)
        .allowsHitTesting(false)
    }

    private func shidePaperView() -> some View {
        Canvas { ctx, _ in
            var s1 = Path()
            s1.move(to: CGPoint(x: 6.0, y: 0))
            s1.addLine(to: CGPoint(x: 13.5, y: 2.2))
            s1.addLine(to: CGPoint(x: 10.4, y: 11.5))
            s1.addLine(to: CGPoint(x: 3.2, y: 8.8))
            s1.closeSubpath()
            ctx.fill(s1, with: .linearGradient(
                Gradient(colors: [Color(hex: "#DED4C0"), Color(hex: "#C5B79E")]),
                startPoint: CGPoint(x: 4, y: 0),
                endPoint: CGPoint(x: 13, y: 12)
            ))

            var s2 = Path()
            s2.move(to: CGPoint(x: 3.2, y: 8.8))
            s2.addLine(to: CGPoint(x: 10.4, y: 11.5))
            s2.addLine(to: CGPoint(x: 14.8, y: 14.2))
            s2.addLine(to: CGPoint(x: 7.6, y: 22.8))
            s2.addLine(to: CGPoint(x: 1.4, y: 20.0))
            s2.closeSubpath()
            ctx.fill(s2, with: .linearGradient(
                Gradient(colors: [Color(hex: "#AFA188"), Color(hex: "#CBC0A8")]),
                startPoint: CGPoint(x: 2, y: 9),
                endPoint: CGPoint(x: 14, y: 22)
            ))

            var s3 = Path()
            s3.move(to: CGPoint(x: 7.6, y: 22.8))
            s3.addLine(to: CGPoint(x: 14.0, y: 25.5))
            s3.addLine(to: CGPoint(x: 9.8, y: 34.0))
            s3.addLine(to: CGPoint(x: 3.0, y: 31.2))
            s3.closeSubpath()
            ctx.fill(s3, with: .linearGradient(
                Gradient(colors: [Color(hex: "#D6CBB6"), Color(hex: "#B5A68C")]),
                startPoint: CGPoint(x: 4, y: 22),
                endPoint: CGPoint(x: 13, y: 34)
            ))

            var s4 = Path()
            s4.move(to: CGPoint(x: 3.0, y: 31.2))
            s4.addLine(to: CGPoint(x: 9.8, y: 34.0))
            s4.addLine(to: CGPoint(x: 6.4, y: 41.0))
            s4.addLine(to: CGPoint(x: 1.2, y: 37.8))
            s4.closeSubpath()
            ctx.fill(s4, with: .color(Color(hex: "#A5967C")))

            var creases = Path()
            creases.move(to: CGPoint(x: 3.2, y: 8.8)); creases.addLine(to: CGPoint(x: 10.4, y: 11.5))
            creases.move(to: CGPoint(x: 1.4, y: 20.0)); creases.addLine(to: CGPoint(x: 7.6, y: 22.8))
            creases.move(to: CGPoint(x: 3.0, y: 31.2)); creases.addLine(to: CGPoint(x: 9.8, y: 34.0))
            ctx.stroke(creases, with: .color(Color(hex: "#524432").opacity(0.42)), lineWidth: 0.65)
        }
        .frame(width: 16, height: 42)
        .shadow(color: .black.opacity(0.58), radius: 2.5, y: 2)
    }

    private func suzuBellAssembly(x: CGFloat, topY: CGFloat) -> some View {
        VStack(spacing: -2) {
            ZStack {
                Capsule().fill(Color(hex: "#8A241D")).frame(width: 7, height: 38)
                VStack(spacing: 4.5) {
                    ForEach(0..<5, id: \.self) { _ in
                        Capsule()
                            .fill(Color(hex: "#CFC2AC").opacity(0.86))
                            .frame(width: 8, height: 3.0)
                            .rotationEffect(.degrees(-24))
                    }
                }
            }

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: "#DFBC6E"), Color(hex: "#8B662A"), Color(hex: "#38260E")],
                            center: UnitPoint(x: 0.36 + physics.tiltX * 0.25, y: 0.32),
                            startRadius: 2,
                            endRadius: 18
                        )
                    )
                    .frame(width: 31, height: 31)
                    .shadow(color: .black.opacity(0.78), radius: 5, y: 4)

                Capsule().fill(Color(hex: "#4A3212").opacity(0.88)).frame(width: 32, height: 2.8)
                Capsule().fill(Color(hex: "#140D06")).frame(width: 2.8, height: 9.5).offset(y: 9.5)
            }
        }
        .rotationEffect(.degrees(physics.bellAngle), anchor: .top)
        .position(x: x, y: topY + 33)
        .allowsHitTesting(false)
    }

    private func chochinLanternAssembly(x: CGFloat, topY: CGFloat) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color(hex: "#14110F")).frame(width: 1.8, height: 22)
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: "#100A08")).frame(width: 20, height: 5)

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#FF682B").opacity(0.48 * physics.flameFlicker),
                                Color(hex: "#D44D18").opacity(0.18 * physics.flameFlicker),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 6,
                            endRadius: 68
                        )
                    )
                    .frame(width: 136, height: 136)

                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: "#FFA658"), Color(hex: "#C93320"), Color(hex: "#6E1810")],
                            center: .center,
                            startRadius: 3,
                            endRadius: 28
                        )
                    )
                    .frame(width: 40, height: 56)
                    .overlay(
                        VStack(spacing: 7.5) {
                            ForEach(0..<5, id: \.self) { _ in
                                Rectangle().fill(Color(hex: "#380808").opacity(0.36)).frame(height: 1)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    )
                    .shadow(color: Color(hex: "#D94E18").opacity(0.62), radius: 12)

                Text("蔵")
                    .font(.system(size: 21, weight: .bold, design: .serif))
                    .foregroundStyle(Color(hex: "#180A06").opacity(0.92))
                    .shadow(color: Color(hex: "#FFD88A").opacity(0.35), radius: 2)
            }
            .frame(width: 44, height: 56)

            RoundedRectangle(cornerRadius: 2).fill(Color(hex: "#100A08")).frame(width: 18, height: 5)
        }
        .rotationEffect(.degrees(physics.lanternAngle), anchor: .top)
        .position(x: x, y: topY + 44)
        .allowsHitTesting(false)
    }

    private func spiritDustMotes(w: CGFloat, h: CGFloat, time: TimeInterval, draftBoost: Double) -> some View {
        Canvas { ctx, size in
            for i in 0..<20 {
                let seed = Double(i) * 1.73
                let baseX = (sin(seed * 3.1) * 0.40 + 0.5) * size.width
                let driftX = sin(time * (0.45 + draftBoost * 0.40) + seed) * (14 + draftBoost * 15) + Double(physics.tiltX) * 18
                let rawY = (1.0 - ((time * (0.025 + draftBoost * 0.020) + Double(i) * 0.056).truncatingRemainder(dividingBy: 1.0))) * size.height
                let alpha = (sin(time * 1.4 + seed) * 0.5 + 0.5) * (0.36 + min(0.26, draftBoost * 0.20))
                let r: CGFloat = (i % 3 == 0) ? 2.0 : 1.2
                let rect = CGRect(x: baseX + driftX - r, y: rawY - r, width: r * 2, height: r * 2)
                let isCoolCenter = abs(baseX - size.width * 0.5) < size.width * 0.16
                let color = isCoolCenter ? Color(hex: "#A8B8D4") : Color(hex: "#F5C67E")
                ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
            }
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
    }
}
