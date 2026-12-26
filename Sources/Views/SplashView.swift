import SwiftUI
import UIKit
import CoreMotion

/// Real-time pendulum + CoreMotion tilt + high-energy paper-whip physics engine for the Kura Vault Corridor.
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

    // Smoothed outward draft strength (0 idle, ~1.45 peeking, ~2.35 unseal gust)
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
        targetDraft = active ? 1.45 : 0.0
        if active {
            lanternVel += 42.0
            bellVel -= 52.0
            for i in 0..<4 {
                shideVels[i] += (i % 2 == 0 ? 92.0 : -98.0)
                shideOutwardVels[i] += 220.0 + Double(i) * 26.0
            }
        }
    }

    func triggerCloseRecoil() {
        targetDraft = 0.0
        lanternVel -= 56.0
        bellVel += 78.0
        shideVels = [-110.0, 126.0, -118.0, 102.0]
        shideOutwardVels = [-135.0, -155.0, -142.0, -125.0]
    }

    func triggerShockwave() {
        targetDraft = 2.35
        lanternVel += 175.0
        bellVel -= 205.0
        shideVels = [320.0, -350.0, 340.0, -305.0]
        shideOutwardVels = [400.0, 445.0, 425.0, 375.0]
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
        draftStrength += (targetDraft - draftStrength) * min(1.0, dt * 9.0)

        let draftFlicker: Double = draftStrength * sin(now * 17.3) * 0.055
        flameFlicker = 0.95 + sin(now * 3.1) * 0.035 + sin(now * 7.3 + 1.1) * 0.02 + draftFlicker

        let breeze: Double = sin(now * 1.15) * 1.8 + sin(now * 2.4 + 0.7) * 0.9
        let targetTiltDeg: Double = Double(-tiltX) * 26.0

        // 1. Heavy Red Chōchin Lantern
        let lanternDraft: Double = draftStrength * (sin(now * 5.8) * 5.0 + 3.6)
        let lanternTarget: Double = targetTiltDeg * 0.95 + breeze * 0.9 + lanternDraft
        let lanternAcc: Double = (lanternTarget - lanternAngle) * 16.0 - lanternVel * 2.3
        lanternVel += lanternAcc * dt
        lanternAngle += lanternVel * dt

        // 2. Antique Brass Suzu Shrine Bell
        let bellDraft: Double = draftStrength * (sin(now * 7.2 + 0.5) * 6.0)
        let bellTarget: Double = targetTiltDeg * 0.85 + breeze * 0.65 + bellDraft
        let bellAcc: Double = (bellTarget - bellAngle) * 24.0 - bellVel * 2.8
        bellVel += bellAcc * dt
        bellAngle += bellVel * dt

        // 3. Four Independent Origami-Folded White Paper Shide Zigzags
        let stiffness: [Double] = [44.0, 52.0, 48.0, 40.0]
        let dampings: [Double] = [2.3, 2.0, 2.2, 2.4]
        for i in 0..<4 {
            let idx: Double = Double(i)
            let phaseBreeze: Double = sin(now * (2.2 + idx * 0.45) + idx * 1.3) * 4.5
                + draftStrength * sin(now * (17.5 + idx * 2.9) + idx) * 15.0
            let target: Double = targetTiltDeg * 1.15 + phaseBreeze
            let acc: Double = (target - shideAngles[i]) * stiffness[i] - shideVels[i] * dampings[i]
            shideVels[i] += acc * dt
            shideAngles[i] += shideVels[i] * dt

            let idleLift: Double = 2.0 + sin(now * (2.7 + idx * 0.5) + idx) * 2.0
            let draftLift: Double = draftStrength * (20.0 + sin(now * (19.0 + idx * 2.8)) * 10.0)
            let pitchTarget: Double = idleLift + draftLift
            let pitchAcc: Double = (pitchTarget - shideOutwardPitch[i]) * 38.0 - shideOutwardVels[i] * 3.2
            shideOutwardVels[i] += pitchAcc * dt
            shideOutwardPitch[i] = max(-14.0, min(42.0, shideOutwardPitch[i] + shideOutwardVels[i] * dt))
        }
    }
}

/// Configuration for a single slender, flexible weathered Washi sealing talisman strip on the Kura vault door.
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
    let flapStrength: Double   // uneven looseness while peeking (0.85...1.50)
    let releaseDelay: Double   // uneven detachment timing on open (0.00...0.35s)
    let flySpeedX: Double
    let flyLiftY: Double
    let flyDropY: Double
    let spinRateY: Double
    let spinRateX: Double
    let spinRateZ: Double
    let scaleBoost: CGFloat

    static func makeDefaultPieces() -> [WashiTalismanPieceSpec] {
        var list: [WashiTalismanPieceSpec] = []
        list.reserveCapacity(10)

        // Seal 1 (Upper seam-crossing: `蔵` | `封`)
        list.append(WashiTalismanPieceSpec(
            id: 0, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.21, baseOffsetX: -16.5, width: 33.0, height: 14.5, baseAngle: -7.0,
            kanji: "蔵", windPhase: 0.3, flapStrength: 1.30, releaseDelay: 0.00,
            flySpeedX: 205.0, flyLiftY: 92.0, flyDropY: 78.0,
            spinRateY: 230.0, spinRateX: 110.0, spinRateZ: -86.0, scaleBoost: 0.95
        ))
        list.append(WashiTalismanPieceSpec(
            id: 1, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.21, baseOffsetX: 14.5, width: 29.0, height: 14.5, baseAngle: -7.0,
            kanji: "封", windPhase: 1.4, flapStrength: 1.40, releaseDelay: 0.04,
            flySpeedX: 225.0, flyLiftY: 108.0, flyDropY: 62.0,
            spinRateY: -250.0, spinRateX: -98.0, spinRateZ: 94.0, scaleBoost: 1.05
        ))

        // Seal 2 (Upper-mid seam-crossing: `封` | `印`)
        list.append(WashiTalismanPieceSpec(
            id: 2, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.31, baseOffsetX: -14.0, width: 28.0, height: 13.5, baseAngle: 9.5,
            kanji: "封", windPhase: 2.1, flapStrength: 0.95, releaseDelay: 0.06,
            flySpeedX: 182.0, flyLiftY: 68.0, flyDropY: 96.0,
            spinRateY: 200.0, spinRateX: -115.0, spinRateZ: -72.0, scaleBoost: 0.84
        ))
        list.append(WashiTalismanPieceSpec(
            id: 3, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.31, baseOffsetX: 15.5, width: 31.0, height: 13.5, baseAngle: 9.5,
            kanji: "印", windPhase: 3.0, flapStrength: 1.15, releaseDelay: 0.19,
            flySpeedX: 196.0, flyLiftY: 74.0, flyDropY: 88.0,
            spinRateY: -215.0, spinRateX: 104.0, spinRateZ: 78.0, scaleBoost: 0.90
        ))

        // Seal 3 (Left overhanging loose seal: `神守`)
        list.append(WashiTalismanPieceSpec(
            id: 4, isLeftDoorSide: true, isTornHalf: false,
            yRatio: 0.41, baseOffsetX: -22.0, width: 40.0, height: 13.0, baseAngle: 12.5,
            kanji: "神守", windPhase: 3.9, flapStrength: 1.50, releaseDelay: 0.02,
            flySpeedX: 235.0, flyLiftY: 58.0, flyDropY: 112.0,
            spinRateY: 265.0, spinRateX: 95.0, spinRateZ: -98.0, scaleBoost: 1.02
        ))

        // Seal 4 (Right overhanging stubborn seal: `開運`)
        list.append(WashiTalismanPieceSpec(
            id: 5, isLeftDoorSide: false, isTornHalf: false,
            yRatio: 0.62, baseOffsetX: 22.0, width: 40.0, height: 13.0, baseAngle: -11.5,
            kanji: "開運", windPhase: 4.8, flapStrength: 1.35, releaseDelay: 0.27,
            flySpeedX: 218.0, flyLiftY: 72.0, flyDropY: 102.0,
            spinRateY: -240.0, spinRateX: -92.0, spinRateZ: 92.0, scaleBoost: 0.98
        ))

        // Seal 5 (Lower seam-crossing: `鎮` | `護`)
        list.append(WashiTalismanPieceSpec(
            id: 6, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.71, baseOffsetX: -15.5, width: 31.0, height: 14.0, baseAngle: -5.5,
            kanji: "鎮", windPhase: 5.5, flapStrength: 1.20, releaseDelay: 0.12,
            flySpeedX: 188.0, flyLiftY: 52.0, flyDropY: 118.0,
            spinRateY: 210.0, spinRateX: 112.0, spinRateZ: -66.0, scaleBoost: 0.86
        ))
        list.append(WashiTalismanPieceSpec(
            id: 7, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.71, baseOffsetX: 14.0, width: 28.0, height: 14.0, baseAngle: -5.5,
            kanji: "護", windPhase: 6.3, flapStrength: 0.90, releaseDelay: 0.31,
            flySpeedX: 175.0, flyLiftY: 48.0, flyDropY: 110.0,
            spinRateY: -195.0, spinRateX: -102.0, spinRateZ: 68.0, scaleBoost: 0.82
        ))

        // Seal 6 (Bottom-most small weathered strip: `禁` | `開`)
        list.append(WashiTalismanPieceSpec(
            id: 8, isLeftDoorSide: true, isTornHalf: true,
            yRatio: 0.81, baseOffsetX: -13.5, width: 27.0, height: 12.5, baseAngle: 4.0,
            kanji: "禁", windPhase: 0.9, flapStrength: 1.10, releaseDelay: 0.22,
            flySpeedX: 165.0, flyLiftY: 40.0, flyDropY: 124.0,
            spinRateY: 185.0, spinRateX: 88.0, spinRateZ: -58.0, scaleBoost: 0.78
        ))
        list.append(WashiTalismanPieceSpec(
            id: 9, isLeftDoorSide: false, isTornHalf: true,
            yRatio: 0.81, baseOffsetX: 14.5, width: 29.0, height: 12.5, baseAngle: 4.0,
            kanji: "開", windPhase: 2.5, flapStrength: 1.25, releaseDelay: 0.35,
            flySpeedX: 192.0, flyLiftY: 46.0, flyDropY: 116.0,
            spinRateY: -205.0, spinRateX: -94.0, spinRateZ: 72.0, scaleBoost: 0.84
        ))

        return list
    }
}

/// Precomputed 3-segment articulated traveling-wave transform for a flexible Washi paper strip.
/// Computes base, mid-fold, and free-tip angles with phase lag so paper bends & snaps like real thin Washi!
private struct WashiPieceTransform {
    let posX: CGFloat
    let posY: CGFloat
    let baseRotY: Double
    let baseRotX: Double
    let baseRotZ: Double
    let midBendY: Double
    let midBendX: Double
    let midBendZ: Double
    let tipBendY: Double
    let tipBendX: Double
    let tipBendZ: Double
    let scale: CGFloat
    let opacity: Double
    let tearReveal: CGFloat
    let baseShade: Double
    let midShade: Double
    let tipShade: Double
    let nearCameraBlur: CGFloat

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
        let t: Double = hasDetached ? min(1.0, localElapsed / 1.02) : 0.0
        let easeOutT: Double = 1.0 - pow(1.0 - t, 2.0)

        // TRAVELING FLEXIBLE PAPER WAVE HARMONICS (completely still when idle; smooth S-wave flutter ONLY when holding or opening!)
        let activeDraft: Double = isOpening ? max(draft, 1.55) : (draft < 0.015 ? 0.0 : draft)
        let clampedDrive: Double = min(1.35, activeDraft * (0.72 + (spec.flapStrength - 0.90) * 0.45))

        let w0A: Double = sin(time * 20.0 + spec.windPhase)
        let w0B: Double = sin(time * 31.5 + spec.windPhase * 1.5)

        // Middle segment lags behind base by 0.95 rad — smooth S-curve ripple without popping toward camera
        let w1A: Double = sin(time * 20.0 + spec.windPhase - 0.95)
        let w1B: Double = sin(time * 31.5 + spec.windPhase * 1.5 - 1.20)

        // Free tip lags by 1.90 rad — graceful trailing paper flutter
        let w2A: Double = sin(time * 20.0 + spec.windPhase - 1.90)
        let w2B: Double = sin(time * 35.0 + spec.windPhase * 1.9 - 2.05)
        let gust: Double = cos(time * 12.0 + spec.windPhase * 0.8)

        // Base stays dead still when idle, lifts gently when holding (never flips toward camera)
        let baseLiftMag: Double = clampedDrive * (7.5 + w0A * 4.5 + gust * 2.0)
        let peekBaseY: Double = dir * max(-4.0, min(16.0, baseLiftMag))
        let peekBaseX: Double = max(-4.0, min(4.0, clampedDrive * (w0B * 2.8)))
        let peekBaseZ: Double = max(-3.0, min(3.0, clampedDrive * (w0A * 2.2)))

        // Mid-section creates gentle outward ripple; strictly clamped so cumulative angle stays graceful
        let midMag: Double = clampedDrive * (9.0 + w1A * 10.5 + w1B * 4.5)
        let midBendY: Double = dir * max(-14.0, min(22.0, midMag))
        let midBendX: Double = max(-7.0, min(7.0, clampedDrive * (w1B * 4.8 + gust * 2.0)))
        let midBendZ: Double = max(-5.0, min(5.0, clampedDrive * (w1A * 3.8)))

        // Free tip trails in a smooth S-wave flutter without ever snapping/folding into the viewer's face
        let tipMag: Double = clampedDrive * (5.5 + w2A * 14.5 + w2B * 6.5)
        let tipBendY: Double = dir * max(-18.0, min(24.0, tipMag))
        let tipBendX: Double = max(-10.0, min(10.0, clampedDrive * (w2B * 6.5 - w1A * 2.5)))
        let tipBendZ: Double = max(-8.0, min(8.0, clampedDrive * (w2A * 5.8 + w2B * 2.2)))

        // Track slightly with the wider-peeking door edges while still attached
        let doorShiftX: Double = hasDetached ? 0.0 : (dir * peekProgress * 7.5)

        // Perspective Z-approach curve: papers fly STRAIGHT TOWARD THE VIEWER'S FACE!
        let zApproach: Double = pow(t, 1.38)
        let swayX: Double = sin(t * 9.0 + spec.windPhase) * 24.0 * t
        let flyX: Double = hasDetached ? (dir * (zApproach * spec.flySpeedX * 0.64) + swayX) : 0.0
        let radialYBias: Double = Double(spec.yRatio - 0.48) * 185.0 * zApproach
        let flyY: Double = hasDetached
            ? (radialYBias - sin(t * Double.pi) * (spec.flyLiftY * 0.68) + cos(t * 11.0 + spec.windPhase) * 15.0 * t)
            : 0.0

        let baseRotY: Double = hasDetached
            ? (peekBaseY + t * spec.spinRateY + sin(t * 15.0 + spec.windPhase) * 30.0 * t)
            : peekBaseY
        let baseRotX: Double = hasDetached
            ? (peekBaseX + t * spec.spinRateX + cos(t * 13.0 + spec.windPhase) * 24.0 * t)
            : peekBaseX
        let baseRotZ: Double = spec.baseAngle + (hasDetached
            ? (easeOutT * spec.spinRateZ + sin(t * 11.0 + spec.windPhase) * 18.0 * t)
            : peekBaseZ)

        let scale: CGFloat = 1.0 + CGFloat(zApproach) * (spec.scaleBoost * 3.15)
        let opacity: Double = t < 0.72 ? 1.0 : max(0.0, 1.0 - (t - 0.72) / 0.28)
        let tearReveal: CGFloat = CGFloat(min(1.0, hasDetached ? t * 4.0 : 0.0))
        let nearCameraBlur: CGFloat = (hasDetached && t > 0.56) ? CGFloat((t - 0.56) * 11.0) : 0.0

        // Per-segment light/shadow shading so creases visibly catch warm lantern light as the paper ripples!
        let baseShade: Double = max(-0.22, min(0.24, sin(baseRotY * Double.pi / 180.0) * 0.24))
        let midShade: Double = max(-0.26, min(0.28, sin((baseRotY + midBendY) * Double.pi / 180.0) * 0.28))
        let tipShade: Double = max(-0.30, min(0.32, sin((baseRotY + midBendY + tipBendY) * Double.pi / 180.0) * 0.32))

        let posX: CGFloat = centerX + spec.baseOffsetX + CGFloat(doorShiftX + flyX)
        let posY: CGFloat = doorTopY + doorHeight * spec.yRatio + CGFloat(flyY)

        return WashiPieceTransform(
            posX: posX,
            posY: posY,
            baseRotY: baseRotY,
            baseRotX: baseRotX,
            baseRotZ: baseRotZ,
            midBendY: midBendY,
            midBendX: midBendX,
            midBendZ: midBendZ,
            tipBendY: tipBendY,
            tipBendX: tipBendX,
            tipBendZ: tipBendZ,
            scale: scale,
            opacity: opacity,
            tearReveal: tearReveal,
            baseShade: baseShade,
            midShade: midShade,
            tipShade: tipShade,
            nearCameraBlur: nearCameraBlur
        )
    }
}

/// Realistic weathered Washi Paper Shape with organic deckled edges & jagged center tear seam.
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

/// Unified ink+paper artwork for a single talisman sheet (rendered inside each flexible segment slice).
private struct WashiSheetArtwork: View {
    let spec: WashiTalismanPieceSpec
    let tearReveal: CGFloat
    let shade: Double

    var body: some View {
        let shape = WashiPaperShape(
            isLeftDoorSide: spec.isLeftDoorSide,
            isTornHalf: spec.isTornHalf,
            tearReveal: tearReveal
        )

        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Color(hex: "#D9CAAE"), Color(hex: "#C2AF8E"), Color(hex: "#9A8667")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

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
                ctx.stroke(border, with: .color(Color(hex: "#94271E").opacity(0.74)), lineWidth: 0.68)
            }
            .clipShape(shape)

            HStack(spacing: 1.5) {
                if spec.isLeftDoorSide {
                    miniHankoStamp().padding(.leading, 3.2)
                    Spacer(minLength: 1)
                    Text(spec.kanji)
                        .font(.system(size: spec.kanji.count > 1 ? 7.5 : 9.0, weight: .black, design: .serif))
                        .foregroundStyle(Color(hex: "#19120D").opacity(0.90))
                        .padding(.trailing, spec.isTornHalf ? 2.5 : 3.5)
                } else {
                    Text(spec.kanji)
                        .font(.system(size: spec.kanji.count > 1 ? 7.5 : 9.0, weight: .black, design: .serif))
                        .foregroundStyle(Color(hex: "#19120D").opacity(0.90))
                        .padding(.leading, spec.isTornHalf ? 2.5 : 3.5)
                    Spacer(minLength: 1)
                    miniHankoStamp().padding(.trailing, 3.2)
                }
            }

            shape.fill(
                shade >= 0
                    ? Color(hex: "#FFE7BA").opacity(shade)
                    : Color.black.opacity(-shade)
            )
        }
        .frame(width: spec.width, height: spec.height)
        .overlay(shape.stroke(Color(hex: "#3E2C1B").opacity(0.45), lineWidth: 0.5))
    }

    private func miniHankoStamp() -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 0.8)
                .stroke(Color(hex: "#96241B").opacity(0.85), lineWidth: 0.7)
                .frame(width: 6.0, height: 6.0)
            Text("印")
                .font(.system(size: 4.2, weight: .bold, design: .serif))
                .foregroundStyle(Color(hex: "#96241B").opacity(0.85))
        }
    }
}

/// 3-Segment Articulated Flexible Paper Talisman View!
/// Base stays glued to door, middle bends with phase lag, and free tip snaps with S-wave curl — genuine flexible paper!
private struct WashiTalismanPieceView: View {
    let spec: WashiTalismanPieceSpec
    let tf: WashiPieceTransform

    var body: some View {
        let hingeAnchor: UnitPoint = spec.isLeftDoorSide ? .leading : .trailing
        let chainDir: CGFloat = spec.isLeftDoorSide ? 1.0 : -1.0
        let segW: CGFloat = spec.width / 3.0
        let overlap: CGFloat = 0.6

        // Segment 2 (Free fluttering tip — low perspective avoids fisheye pop-out)
        let tipSeg = sliceView(segmentIndex: 2, segW: segW, shade: tf.tipShade)
            .rotation3DEffect(.degrees(tf.tipBendY), axis: (x: 0, y: 1, z: 0), anchor: hingeAnchor, perspective: 0.16)
            .rotation3DEffect(.degrees(tf.tipBendX), axis: (x: 1, y: 0, z: 0), anchor: hingeAnchor, perspective: 0.16)
            .rotationEffect(.degrees(tf.tipBendZ), anchor: hingeAnchor)

        // Segment 1 (Mid flex bend + chained tip)
        let midSeg = sliceView(segmentIndex: 1, segW: segW, shade: tf.midShade)
            .overlay {
                tipSeg.offset(x: chainDir * (segW - overlap))
            }
            .rotation3DEffect(.degrees(tf.midBendY), axis: (x: 0, y: 1, z: 0), anchor: hingeAnchor, perspective: 0.18)
            .rotation3DEffect(.degrees(tf.midBendX), axis: (x: 1, y: 0, z: 0), anchor: hingeAnchor, perspective: 0.18)
            .rotationEffect(.degrees(tf.midBendZ), anchor: hingeAnchor)

        // Segment 0 (Glued base + chained mid & tip, anchored so full sheet centers at tf.posX)
        let baseShiftX: CGFloat = -chainDir * segW

        return sliceView(segmentIndex: 0, segW: segW, shade: tf.baseShade)
            .overlay {
                midSeg.offset(x: chainDir * (segW - overlap))
            }
            .shadow(
                color: .black.opacity(0.68),
                radius: 2.2 + CGFloat(abs(tf.midBendY)) * 0.04,
                x: CGFloat(spec.isLeftDoorSide ? -1.0 : 1.0) * CGFloat(abs(tf.midBendY)) * 0.05,
                y: 1.8 + CGFloat(abs(tf.tipBendY)) * 0.03
            )
            .scaleEffect(tf.scale, anchor: hingeAnchor)
            .rotation3DEffect(.degrees(tf.baseRotY), axis: (x: 0, y: 1, z: 0), anchor: hingeAnchor, perspective: 0.24)
            .rotation3DEffect(.degrees(tf.baseRotX), axis: (x: 1, y: 0, z: 0), anchor: hingeAnchor, perspective: 0.24)
            .rotationEffect(.degrees(tf.baseRotZ), anchor: hingeAnchor)
            .blur(radius: tf.nearCameraBlur)
            .position(x: tf.posX + baseShiftX, y: tf.posY)
            .opacity(tf.opacity)
    }

    private func sliceView(segmentIndex: Int, segW: CGFloat, shade: Double) -> some View {
        // segmentIndex 0 = glued base, 1 = middle, 2 = free tip
        let artOffsetX: CGFloat = {
            if spec.isLeftDoorSide {
                // Base is left slice (+segW), middle is center (0), tip is right slice (-segW)
                return CGFloat(1 - segmentIndex) * segW
            } else {
                // Base is right slice (-segW), middle is center (0), tip is left slice (+segW)
                return CGFloat(segmentIndex - 1) * segW
            }
        }()

        return WashiSheetArtwork(spec: spec, tearReveal: tf.tearReveal, shade: shade)
            .offset(x: artOffsetX)
            .frame(width: segW + 0.8, height: spec.height)
            .clipped()
    }
}

/// Precomputed animation state for the Hero Talisman that flutters like real flexible paper on the wind,
/// slaps horizontally across the middle of the iPhone glass (edge-cropped), clings briefly, then peels & slides slowly down!
private struct ScreenSlapState {
    let visible: Bool
    let posX: CGFloat
    let posY: CGFloat
    let scale: CGFloat
    let rotX: Double
    let rotY: Double
    let rotZ: Double
    let opacity: Double
    let blur: CGFloat
    let cornerCurl: Double
    let unrollProgress: Double
    // 3-segment flexible paper wing articulation (left wing & right wing bend around center segment)
    let leftWingY: Double
    let leftWingX: Double
    let leftWingZ: Double
    let leftShade: Double
    let rightWingY: Double
    let rightWingX: Double
    let rightWingZ: Double
    let rightShade: Double
    let centerShade: Double

    static func compute(elapsed: Double, screenW: CGFloat, screenH: CGFloat) -> ScreenSlapState {
        // Phase 0: Before launch (0.00 - 0.05s) or after fully drifted away
        if elapsed < 0.05 || elapsed > 2.82 {
            return ScreenSlapState(
                visible: false, posX: screenW * 0.44, posY: screenH * 0.42,
                scale: 0.14, rotX: 0, rotY: 0, rotZ: 0, opacity: 0, blur: 0,
                cornerCurl: 0, unrollProgress: 0,
                leftWingY: 0, leftWingX: 0, leftWingZ: 0, leftShade: 0,
                rightWingY: 0, rightWingX: 0, rightWingZ: 0, rightShade: 0, centerShade: 0
            )
        }

        // Centered horizontal landing across the middle band of the glass (slightly crooked & edge-cropped)
        let slapTargetX: CGFloat = screenW * 0.50
        let slapTargetY: CGFloat = screenH * 0.49
        let landingAngle: Double = -6.5

        // Phase 1: Graceful wind-carried flutter from the vault door -> wings ripple in 3D then slap flat onto the glass (0.05s -> 1.08s)
        if elapsed < 1.08 {
            let p: Double = (elapsed - 0.05) / 1.03
            let smoothP: Double = p * p * (3.0 - 2.0 * p)
            let approachEase: Double = 1.0 - pow(1.0 - p, 2.0)

            // Detaches from the door seam and drifts on an expressive S-curve gust
            let startX: CGFloat = screenW * 0.40
            let startY: CGFloat = screenH * 0.36
            let windSwayX: CGFloat = CGFloat(sin(p * Double.pi * 2.1) * 58.0 * (1.0 - p * 0.88))
            let windArcY: CGFloat = CGFloat(-sin(p * Double.pi * 1.25) * 64.0 * (1.0 - p * 0.50))

            let posX: CGFloat = startX + (slapTargetX - startX) * CGFloat(smoothP) + windSwayX
            let posY: CGFloat = startY + (slapTargetY - startY) * CGFloat(smoothP) + windArcY
            let scale: CGFloat = 0.14 + CGFloat(approachEase) * 0.86

            // Unroll/flatten happens in the final ~36% of flight as the center meets the glass first and the wings slap flat
            let unrollT: Double = max(0.0, min(1.0, (p - 0.62) / 0.38))
            let unrollSmooth: Double = unrollT * unrollT * (3.0 - 2.0 * unrollT)
            let flutterAmp: Double = 1.0 - unrollSmooth
            let settle: Double = 1.0 - smoothP

            // Organic travelling wave across the 3 segments (left wing leads, center follows, right wing trails with phase lag!)
            let wavePhase: Double = elapsed * 13.5
            let leftWingY: Double = flutterAmp * (38.0 * sin(wavePhase) + 22.0)
            let leftWingX: Double = flutterAmp * (16.0 * cos(wavePhase * 0.82))
            let leftWingZ: Double = flutterAmp * (7.5 * sin(wavePhase * 0.90 + 0.5))

            let rightWingY: Double = flutterAmp * (42.0 * sin(wavePhase - 1.35) - 24.0)
            let rightWingX: Double = flutterAmp * (18.0 * cos(wavePhase * 0.82 - 1.15))
            let rightWingZ: Double = flutterAmp * (8.5 * sin(wavePhase * 0.90 - 1.2))

            let leftShade: Double = max(-0.24, min(0.18, sin(wavePhase) * 0.18 * flutterAmp))
            let rightShade: Double = max(-0.26, min(0.18, sin(wavePhase - 1.35) * 0.18 * flutterAmp))
            let centerShade: Double = max(-0.12, min(0.12, cos(wavePhase * 0.6) * 0.08 * flutterAmp))

            let rotY: Double = flutterAmp * (-32.0 + sin(p * Double.pi * 2.4) * 18.0)
            let rotX: Double = flutterAmp * (28.0 + cos(p * Double.pi * 1.9) * 14.0)
            let rotZ: Double = 58.0 + smoothP * (landingAngle - 58.0) + sin(p * Double.pi * 1.8) * 11.0 * settle
            let opacity: Double = min(1.0, p * 3.2)
            let blur: CGFloat = CGFloat(max(0.0, flutterAmp * 1.8))
            let cornerCurl: Double = flutterAmp * 26.0 + 1.5

            return ScreenSlapState(
                visible: true, posX: posX, posY: posY, scale: scale,
                rotX: rotX, rotY: rotY, rotZ: rotZ, opacity: opacity, blur: blur,
                cornerCurl: cornerCurl, unrollProgress: unrollSmooth,
                leftWingY: leftWingY, leftWingX: leftWingX, leftWingZ: leftWingZ, leftShade: leftShade,
                rightWingY: rightWingY, rightWingX: rightWingX, rightWingZ: rightWingZ, rightShade: rightShade,
                centerShade: centerShade
            )
        }

        // Phase 2: Clings horizontally to the middle of the glass & outer corner gently begins to peel (1.08s -> 1.50s)
        if elapsed < 1.50 {
            let stickT: Double = (elapsed - 1.08) / 0.42
            let softSettle: Double = exp(-stickT * 9.0) * cos(stickT * 16.0) * 0.012
            let scale: CGFloat = 1.00 + CGFloat(softSettle)
            let creepCurve: Double = stickT * stickT
            let posX: CGFloat = slapTargetX - CGFloat(creepCurve * 4.5)
            let posY: CGFloat = slapTargetY + CGFloat(creepCurve * 13.0)
            let rotZ: Double = landingAngle - creepCurve * 1.2 + sin(elapsed * 11.0) * 0.14
            let cornerCurl: Double = 1.5 + creepCurve * 5.0

            // Tiny natural paper ripple on landing impact that dampens, then right edge starts to curl off the glass
            let impactDamp: Double = exp(-stickT * 7.5)
            let leftWingY: Double = impactDamp * 6.0 * sin(stickT * 18.0)
            let rightWingY: Double = -impactDamp * 7.0 * sin(stickT * 18.0 - 0.8) - creepCurve * 9.0
            let rightWingX: Double = creepCurve * 5.0
            let rightShade: Double = -creepCurve * 0.08

            return ScreenSlapState(
                visible: true, posX: posX, posY: posY, scale: scale,
                rotX: creepCurve * 1.8, rotY: 0.0, rotZ: rotZ, opacity: 1.0, blur: 0.0,
                cornerCurl: cornerCurl, unrollProgress: 1.0,
                leftWingY: leftWingY, leftWingX: 0, leftWingZ: 0, leftShade: 0,
                rightWingY: rightWingY, rightWingX: rightWingX, rightWingZ: -creepCurve * 1.5, rightShade: rightShade,
                centerShade: 0
            )
        }

        // Phase 3: Slowly peels from the wings & glides gently downward off the bottom edge (1.50s -> 2.76s)
        let slideT: Double = min(1.0, (elapsed - 1.50) / 1.26)
        let slipCurve: Double = pow(slideT, 1.55)
        let driftX: CGFloat = CGFloat(sin(slideT * 2.4) * 14.0 - slipCurve * 32.0)
        let dropY: CGFloat = CGFloat(slipCurve) * (screenH * 0.96)
        let posX: CGFloat = slapTargetX - 4.5 + driftX
        let posY: CGFloat = slapTargetY + 13.0 + dropY
        let scale: CGFloat = 1.00 - CGFloat(slipCurve) * 0.04
        let rotX: Double = 1.8 + slipCurve * 14.0
        let rotY: Double = sin(slideT * 3.0) * 6.0
        let rotZ: Double = (landingAngle - 1.2) - slipCurve * 9.0
        let opacity: Double = slideT < 0.76 ? 1.0 : max(0.0, 1.0 - (slideT - 0.76) / 0.24)

        // Wings flutter softly again as it peels off the glass and falls
        let fallWave: Double = elapsed * 8.5
        let peelAmp: Double = min(1.0, slideT * 1.6)
        let leftWingY: Double = peelAmp * (14.0 + 10.0 * sin(fallWave))
        let leftWingX: Double = peelAmp * (8.0 * cos(fallWave * 0.8))
        let leftWingZ: Double = peelAmp * (3.0 * sin(fallWave))

        let rightWingY: Double = -9.0 - peelAmp * (18.0 + 12.0 * sin(fallWave - 1.1))
        let rightWingX: Double = 5.0 + peelAmp * (10.0 * cos(fallWave * 0.8 - 1.0))
        let rightWingZ: Double = -1.5 - peelAmp * (4.0 * sin(fallWave - 1.1))

        return ScreenSlapState(
            visible: opacity > 0.01, posX: posX, posY: posY, scale: scale,
            rotX: rotX, rotY: rotY, rotZ: rotZ, opacity: opacity, blur: CGFloat(slipCurve * 1.0),
            cornerCurl: 6.5 + slipCurve * 24.0, unrollProgress: 1.0,
            leftWingY: leftWingY, leftWingX: leftWingX, leftWingZ: leftWingZ, leftShade: peelAmp * 0.06 * sin(fallWave),
            rightWingY: rightWingY, rightWingX: rightWingX, rightWingZ: rightWingZ, rightShade: -0.08 - peelAmp * 0.10,
            centerShade: -peelAmp * 0.04
        )
    }
}

/// Unified horizontal Aged Washi sealing ofuda artwork matching the exact color palette of the door talismans!
private struct ScreenSlapArtwork: View {
    let w: CGFloat
    let h: CGFloat
    let shade: Double

    var body: some View {
        ZStack {
            // Exact same Aged Washi parchment palette as WashiSheetArtwork on the door (#D9CAAE -> #C2AF8E -> #9A8667)
            RoundedRectangle(cornerRadius: 4.0, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "#D9CAAE"),
                            Color(hex: "#C2AF8E"),
                            Color(hex: "#9A8667")
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Washi fibers, subtle age spots, fold creases & double vermilion border (#94271E matching door sheets)
            Canvas { ctx, size in
                // 1. Soft aged tea-stain mottling
                let spots: [(CGFloat, CGFloat, CGFloat, Double)] = [
                    (0.14, 0.22, 0.24, 0.10),
                    (0.84, 0.24, 0.22, 0.09),
                    (0.28, 0.72, 0.26, 0.08),
                    (0.76, 0.74, 0.24, 0.11),
                    (0.50, 0.48, 0.22, 0.06)
                ]
                for (sx, sy, sr, op) in spots {
                    let radius = min(size.width, size.height) * sr
                    let rect = CGRect(
                        x: size.width * sx - radius,
                        y: size.height * sy - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                    ctx.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(
                            Gradient(colors: [
                                Color(hex: "#6E5A3E").opacity(op),
                                Color(hex: "#6E5A3E").opacity(op * 0.4),
                                Color.clear
                            ]),
                            center: CGPoint(x: rect.midX, y: rect.midY),
                            startRadius: 2,
                            endRadius: radius
                        )
                    )
                }

                // 2. Washi paper fibers (exact #6E5A3E + pale highlights matching WashiSheetArtwork)
                for i in 0..<52 {
                    let fy: CGFloat = size.height * CGFloat((i * 19 + 5) % 94 + 3) / 100.0
                    let fx1: CGFloat = CGFloat((i * 29) % 72) / 100.0 * size.width
                    let fx2: CGFloat = fx1 + size.width * (0.12 + CGFloat(i % 5) * 0.05)
                    var fp = Path()
                    fp.move(to: CGPoint(x: fx1, y: fy))
                    fp.addLine(to: CGPoint(x: fx2, y: fy + (i % 2 == 0 ? 1.8 : -1.6)))
                    let fiberColor = (i % 3 == 0)
                        ? Color(hex: "#EFE4CE").opacity(0.24)
                        : Color(hex: "#6E5A3E").opacity(0.26)
                    ctx.stroke(fp, with: .color(fiberColor), lineWidth: i % 4 == 0 ? 1.2 : 0.8)
                }

                // 3. Subtle fold creases across the strip
                let creases: [(CGPoint, CGPoint, CGFloat)] = [
                    (CGPoint(x: size.width * 0.33, y: 0), CGPoint(x: size.width * 0.34, y: size.height), 1.8),
                    (CGPoint(x: size.width * 0.66, y: 0), CGPoint(x: size.width * 0.65, y: size.height), 1.8)
                ]
                for (p1, p2, lw) in creases {
                    var sp = Path()
                    sp.move(to: p1); sp.addLine(to: p2)
                    ctx.stroke(sp, with: .color(Color(hex: "#3E2C1B").opacity(0.11)), lineWidth: lw)
                }

                // 4. Subtle edge darkening matching WashiSheetArtwork (#3E2C1B)
                ctx.stroke(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#3E2C1B").opacity(0.24)), lineWidth: 12.0)

                // 5. Double vermilion shrine border (#94271E matching door talismans)
                let outerPadX: CGFloat = 22.0
                let outerPadY: CGFloat = 15.0
                let innerPadX: CGFloat = outerPadX + 7.0
                let innerPadY: CGFloat = outerPadY + 7.0
                ctx.stroke(
                    Path(CGRect(x: outerPadX, y: outerPadY, width: size.width - outerPadX * 2, height: size.height - outerPadY * 2)),
                    with: .color(Color(hex: "#94271E").opacity(0.78)),
                    lineWidth: 3.4
                )
                ctx.stroke(
                    Path(CGRect(x: innerPadX, y: innerPadY, width: size.width - innerPadX * 2, height: size.height - innerPadY * 2)),
                    with: .color(Color(hex: "#94271E").opacity(0.44)),
                    lineWidth: 1.4
                )
            }

            // Horizontal Japanese brush calligraphy + vermilion Hanko seals (exact #19120D & #96241B colors)
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .stroke(Color(hex: "#96241B").opacity(0.85), lineWidth: 2.6)
                        .frame(width: 48, height: 48)
                    Text("蔵印")
                        .font(.system(size: 18, weight: .black, design: .serif))
                        .foregroundStyle(Color(hex: "#96241B").opacity(0.85))
                }
                .rotationEffect(.degrees(-6))

                HStack(spacing: 8) {
                    Text("蔵")
                    Text("封")
                    Text("神")
                    Text("護")
                }
                .font(.system(size: 58, weight: .black, design: .serif))
                .foregroundStyle(Color(hex: "#19120D").opacity(0.90))
                .shadow(color: Color(hex: "#3E2C1B").opacity(0.20), radius: 1.2, x: 1, y: 1)

                ZStack {
                    Circle()
                        .stroke(Color(hex: "#96241B").opacity(0.82), lineWidth: 2.4)
                        .frame(width: 44, height: 44)
                    Text("秘蔵")
                        .font(.system(size: 14, weight: .black, design: .serif))
                        .foregroundStyle(Color(hex: "#96241B").opacity(0.82))
                }
                .rotationEffect(.degrees(7))
            }
            .padding(.horizontal, 36)

            // Subtle ambient night shading so it sits naturally in the moonlit scene without losing its true washi color
            LinearGradient(
                colors: [
                    Color(hex: "#FFE7BA").opacity(0.06),
                    Color.clear,
                    Color.black.opacity(0.14)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Dynamic per-segment bend light/shadow (same physical cue as WashiSheetArtwork)
            if abs(shade) > 0.005 {
                (shade >= 0 ? Color(hex: "#FFE7BA").opacity(shade) : Color.black.opacity(-shade))
            }
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .stroke(Color(hex: "#3E2C1B").opacity(0.55), lineWidth: 1.0)
        )
    }
}

/// 3-Segment Articulated Flexible Paper Hero Talisman!
/// Left & right wings bend independently in 3D as it flutters on the wind, slaps flat onto the glass, then peels & slides slowly down.
private struct ScreenSlapTalismanView: View {
    let state: ScreenSlapState
    let screenW: CGFloat
    let screenH: CGFloat

    var body: some View {
        let w: CGFloat = screenW * 1.18
        let h: CGFloat = min(screenH * 0.36, 310)
        let segW: CGFloat = w / 3.0
        let overlap: CGFloat = 1.2

        let leftWing = sliceView(segmentIndex: 0, w: w, h: h, segW: segW, shade: state.leftShade)
            .rotation3DEffect(.degrees(state.leftWingY), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: 0.22)
            .rotation3DEffect(.degrees(state.leftWingX), axis: (x: 1, y: 0, z: 0), anchor: .trailing, perspective: 0.22)
            .rotationEffect(.degrees(state.leftWingZ), anchor: .trailing)

        let rightWing = sliceView(segmentIndex: 2, w: w, h: h, segW: segW, shade: state.rightShade)
            .rotation3DEffect(.degrees(state.rightWingY), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.22)
            .rotation3DEffect(.degrees(state.rightWingX), axis: (x: 1, y: 0, z: 0), anchor: .leading, perspective: 0.22)
            .rotationEffect(.degrees(state.rightWingZ), anchor: .leading)

        return sliceView(segmentIndex: 1, w: w, h: h, segW: segW, shade: state.centerShade)
            .overlay {
                leftWing.offset(x: -(segW - overlap))
            }
            .overlay {
                rightWing.offset(x: (segW - overlap))
            }
            .shadow(color: Color.black.opacity(0.72), radius: 16, x: 2, y: 10)
            .scaleEffect(state.scale)
            .rotation3DEffect(.degrees(state.rotY), axis: (x: 0, y: 1, z: 0), perspective: 0.34)
            .rotation3DEffect(.degrees(state.rotX), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.34)
            .rotationEffect(.degrees(state.rotZ))
            .blur(radius: state.blur > 0.05 ? state.blur : 0)
            .position(x: state.posX, y: state.posY)
            .opacity(state.opacity)
            .allowsHitTesting(false)
    }

    private func sliceView(segmentIndex: Int, w: CGFloat, h: CGFloat, segW: CGFloat, shade: Double) -> some View {
        // segmentIndex: 0 = left third (+segW), 1 = center third (0), 2 = right third (-segW)
        let artOffsetX: CGFloat = CGFloat(1 - segmentIndex) * segW
        return ScreenSlapArtwork(w: w, h: h, shade: shade)
            .offset(x: artOffsetX)
            .frame(width: segW, height: h)
            .clipped()
    }
}

/// 100% Pure SwiftUI Craft: Dark Midnight 1-Point Perspective Corridor Leading to the Iconic Mystery Vault Doors
/// Zero AI images — high-clarity Conan-style carved mahogany-walnut double doors, wider peek-ajar reveal into
/// pitch-black void with intermittent eerie violet glints, 3-segment flexible paper-wave Washi talismans,
/// and a hero talisman that slaps onto the screen glass before sliding down on vault entry.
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

            let doorAreaWidth: CGFloat = min(w * 0.52, 232.0)
            let doorAreaHeight: CGFloat = min(h * 0.42, 368.0)
            let halfDoorW: CGFloat = doorAreaWidth / 2.0
            let doorTopY: CGFloat = h * 0.28
            let doorBottomY: CGFloat = doorTopY + doorAreaHeight
            let doorLeftX: CGFloat = (w - doorAreaWidth) / 2.0
            let doorRightX: CGFloat = doorLeftX + doorAreaWidth

            TimelineView(.animation) { timeline in
                let now: Double = timeline.date.timeIntervalSince1970
                let _ = updatePhysics(timeline.date)
                let elapsedSinceUnseal: Double = unsealStartTime.map { max(0.0, now - $0) } ?? 0.0
                let blowProgress: Double = min(1.0, elapsedSinceUnseal / 1.15)

                // Intermittent eerie violet glint harmonics ("สีดำแบบมีแสงสีม่วงแวบๆ")
                let glintWaveA: Double = pow(max(0.0, sin(now * 2.7) * sin(now * 6.3 + 0.9)), 2.6)
                let glintWaveB: Double = pow(max(0.0, cos(now * 3.9 + 1.4) * sin(now * 8.1)), 3.2)
                let violetGlint: Double = min(1.0, glintWaveA * 0.85 + glintWaveB * 0.70)
                let interiorReveal: Double = max(peekProgress, isOpening ? min(1.0, elapsedSinceUnseal * 3.0) : 0.0)
                let slapState = isOpening
                    ? ScreenSlapState.compute(elapsed: elapsedSinceUnseal, screenW: w, screenH: h)
                    : ScreenSlapState.compute(elapsed: 0, screenW: w, screenH: h)

                ZStack {
                    // 0. Deepest Pitch-Black Void
                    Color(hex: "#020204").ignoresSafeArea()

                    // 1. Pitch-Black Mysterious Interior Behind Doors + Intermittent Violet Glints ("แวบๆ")
                    ZStack {
                        LinearGradient(
                            colors: [
                                Color(hex: "#010103"),
                                Color(hex: "#030208"),
                                Color(hex: "#020105"),
                                Color(hex: "#000001")
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        // Deep purple ambient breath deep inside the pitch black
                        RadialGradient(
                            colors: [
                                Color(hex: "#5B24B8").opacity((0.12 + violetGlint * 0.36) * interiorReveal),
                                Color(hex: "#281054").opacity((0.10 + violetGlint * 0.18) * interiorReveal),
                                Color.clear
                            ],
                            center: UnitPoint(x: 0.5 + sin(now * 1.4) * 0.08, y: 0.44 + cos(now * 1.1) * 0.05),
                            startRadius: 2,
                            endRadius: doorAreaWidth * 0.58
                        )

                        // Sharp intermittent violet shimmer glint streak flashing inside the darkness
                        if interiorReveal > 0.05 && violetGlint > 0.08 {
                            Ellipse()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            Color(hex: "#D6A8FF").opacity(0.55 * violetGlint * interiorReveal),
                                            Color(hex: "#8A3FFC").opacity(0.32 * violetGlint * interiorReveal),
                                            Color.clear
                                        ],
                                        center: .center,
                                        startRadius: 1,
                                        endRadius: doorAreaWidth * 0.28
                                    )
                                )
                                .frame(width: doorAreaWidth * 0.34, height: doorAreaHeight * 0.52)
                                .offset(x: CGFloat(sin(now * 2.1) * 14.0), y: CGFloat(cos(now * 1.7) * 22.0))
                                .blur(radius: 10)
                        }

                        // Tiny violet spirit glints winking in the black void
                        if interiorReveal > 0.10 {
                            Canvas { ctx, size in
                                for i in 0..<6 {
                                    let seed: Double = Double(i) * 1.83 + 0.7
                                    let blink: Double = pow(max(0.0, sin(now * (3.2 + Double(i) * 0.7) + seed)), 5.0)
                                    guard blink > 0.12 else { continue }
                                    let px: CGFloat = size.width * (0.34 + CGFloat((i * 19) % 33) / 100.0)
                                    let py: CGFloat = size.height * (0.24 + CGFloat((i * 27) % 52) / 100.0)
                                    let r: CGFloat = 1.6 + CGFloat(blink) * 2.2
                                    let rect = CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)
                                    ctx.fill(Path(ellipseIn: rect), with: .color(Color(hex: "#CFA0FF").opacity(blink * 0.85 * interiorReveal)))
                                }
                            }
                        }
                    }
                    .frame(width: doorAreaWidth + 12, height: doorAreaHeight + 12)
                    .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)

                    // 2. Full 1-Point Perspective Corridor Scene
                    ZStack {
                        perspectiveCorridorArchitecture(
                            w: w,
                            h: h,
                            doorLeftX: doorLeftX,
                            doorRightX: doorRightX,
                            doorTopY: doorTopY,
                            doorBottomY: doorBottomY,
                            flicker: physics.flameFlicker,
                            peekDraft: peekProgress,
                            violetGlint: violetGlint
                        )

                        vaultDoorFrame(w: w, doorW: doorAreaWidth, doorH: doorAreaHeight, topY: doorTopY)

                        // 3. Iconic High-Clarity Detective-Conan-Style Carved Wood Double Doors (Pull TOWARD VIEWER!)
                        HStack(spacing: 0) {
                            vaultDoorLeaf(isLeft: true, width: halfDoorW, height: doorAreaHeight)
                                .rotation3DEffect(
                                    .degrees(-doorOpenAngle),
                                    axis: (x: 0, y: 1, z: 0),
                                    anchor: .leading,
                                    anchorZ: 0,
                                    perspective: 0.44
                                )

                            vaultDoorLeaf(isLeft: false, width: halfDoorW, height: doorAreaHeight)
                                .rotation3DEffect(
                                    .degrees(doorOpenAngle),
                                    axis: (x: 0, y: 1, z: 0),
                                    anchor: .trailing,
                                    anchorZ: 0,
                                    perspective: 0.44
                                )
                        }
                        .frame(width: doorAreaWidth, height: doorAreaHeight)
                        .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)

                        // 3b. Center Seam & Subtle Escaping Violet Glint Mist when Peeking Wide
                        ZStack {
                            Rectangle()
                                .fill(Color.black.opacity(0.90))
                                .frame(width: 2.2, height: doorAreaHeight - 2)
                                .opacity(doorOpenAngle > 4 ? 0 : 1)

                            if peekProgress > 0.04 {
                                Rectangle()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color.clear,
                                                Color(hex: "#9B5CFF").opacity((0.08 + violetGlint * 0.24) * peekProgress),
                                                Color(hex: "#5824A8").opacity((0.06 + violetGlint * 0.14) * peekProgress),
                                                Color.clear
                                            ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .frame(width: 18 + CGFloat(peekProgress) * 28, height: doorAreaHeight - 10)
                                    .blur(radius: 12)
                            }
                        }
                        .position(x: w / 2, y: doorTopY + doorAreaHeight / 2)
                        .opacity(doorOpenAngle > 42 ? 0 : 1)
                        .allowsHitTesting(false)

                        // 4. Multi-Layer 3-Segment Flexible Washi Talismans (Rippling Paper Wave!)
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

                        // 8. Four Wall-Mounted Japanese Andon Sconces
                        corridorWallSconces(
                            w: w,
                            h: h,
                            doorLeftX: doorLeftX,
                            doorRightX: doorRightX,
                            doorTopY: doorTopY,
                            doorBottomY: doorBottomY,
                            flicker: physics.flameFlicker
                        )

                        // 9. Floating Dust Motes
                        spiritDustMotes(w: w, h: h, time: now, draftBoost: physics.draftStrength)

                        // 10. Soft Depth Vignette (preserves clear door visibility in center!)
                        RadialGradient(
                            colors: [
                                Color.clear,
                                Color(hex: "#040407").opacity(0.22),
                                Color(hex: "#020204").opacity(0.76)
                            ],
                            center: UnitPoint(x: 0.5 + physics.tiltX * 0.04, y: 0.46),
                            startRadius: w * 0.30,
                            endRadius: h * 0.64
                        )
                        .allowsHitTesting(false)
                    }
                    .scaleEffect(cameraZoom, anchor: UnitPoint(x: 0.5, y: 0.49))
                    .offset(x: physics.tiltX * -8, y: physics.tiltY * -5)

                    // 11. Deep Obsidian Atmospheric Veil on Surge Entry
                    RadialGradient(
                        colors: [
                            Color(hex: "#0B0716").opacity(0.95),
                            Color(hex: "#020204")
                        ],
                        center: .center,
                        startRadius: 10,
                        endRadius: h * 0.72
                    )
                    .ignoresSafeArea()
                    .opacity(exitDarkVeilOpacity)
                    .allowsHitTesting(false)

                    // 11b. HERO SCREEN-SLAP TALISMAN (flies onto iPhone glass, sticks briefly, then slides down & vanishes!)
                    if slapState.visible {
                        ScreenSlapTalismanView(state: slapState, screenW: w, screenH: h)
                    }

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
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.07, execute: work)
                            } else if isPeeking {
                                let dy = pressStartPoint.y - value.location.y
                                if dy > 34 {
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
                try? await Task.sleep(nanoseconds: 240_000_000)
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

    // MARK: - Press-and-Hold Wider Dark Peek-Ajar Gimmick (32° Pull-Open!)

    private func beginDoorPeek() {
        guard !isOpening && !isPeeking else { return }
        isPeeking = true
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.85)
        physics.setPeeking(true)

        withAnimation(.timingCurve(0.22, 0.88, 0.28, 1.0, duration: 0.46)) {
            doorOpenAngle = 32.0
            peekProgress = 1.0
            cameraZoom = 1.12
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            guard isPeeking && !isOpening else { return }
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.48)
        }
    }

    private func endDoorPeek() {
        guard isPeeking && !isOpening else { return }
        isPeeking = false
        physics.setPeeking(false)

        withAnimation(.timingCurve(0.32, 0.0, 0.22, 1.0, duration: 0.36)) {
            doorOpenAngle = 0.0
            peekProgress = 0.0
            cameraZoom = 1.0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            guard !isOpening && !isPeeking else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.72)
            physics.triggerCloseRecoil()
        }
    }

    // MARK: - Unseal + Screen-Slap Talisman + Outward 3D Door Swing + High-Momentum Corridor Surge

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
            withAnimation(.timingCurve(0.22, 0.85, 0.26, 1.0, duration: 1.02)) {
                doorOpenAngle = 86.0
            }
            withAnimation(.timingCurve(0.46, 0.04, 0.22, 1.0, duration: 1.16)) {
                cameraZoom = 3.25
            }
        }

        // Soft tactile paper-land haptic right as the floating horizontal talisman settles onto the glass (1.04s)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.04) {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.88)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.44) {
            withAnimation(.easeIn(duration: 0.68)) {
                exitDarkVeilOpacity = 0.94
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.48) {
            withAnimation(.easeOut(duration: 0.30)) {
                sceneOpacity = 0.0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.78) {
            physics.stop()
            onFinished()
        }
    }

    // MARK: - Multi-Layer Flexible Washi Talismans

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
                    .fill(isRedSealBit ? Color(hex: "#9E2E24") : Color(hex: "#D2C2A6"))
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

    // MARK: - 1-Point Perspective Corridor Architecture

    private func perspectiveCorridorArchitecture(
        w: CGFloat,
        h: CGFloat,
        doorLeftX: CGFloat,
        doorRightX: CGFloat,
        doorTopY: CGFloat,
        doorBottomY: CGFloat,
        flicker: Double,
        peekDraft: Double,
        violetGlint: Double
    ) -> some View {
        let frameLeft = doorLeftX - 16
        let frameRight = doorRightX + 16
        let frameTop = doorTopY - 18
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

                // 1. CEILING
                var ceilPath = Path()
                ceilPath.move(to: tl); ceilPath.addLine(to: tr); ceilPath.addLine(to: itr); ceilPath.addLine(to: itl); ceilPath.closeSubpath()
                ctx.fill(ceilPath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#050407"), Color(hex: "#140E0A")]),
                    startPoint: CGPoint(x: size.width / 2, y: 0),
                    endPoint: CGPoint(x: size.width / 2, y: frameTop)
                ))

                for i in 0...8 {
                    let t = CGFloat(i) / 8.0
                    var p = Path()
                    p.move(to: CGPoint(x: t * size.width, y: 0))
                    p.addLine(to: CGPoint(x: frameLeft + t * (frameRight - frameLeft), y: frameTop))
                    ctx.stroke(p, with: .color(Color(hex: "#211610").opacity(0.70)), lineWidth: 5)
                    ctx.stroke(p, with: .color(Color.black.opacity(0.88)), lineWidth: 1.4)
                }
                for d in [0.22, 0.54, 0.80] as [CGFloat] {
                    let y = d * frameTop
                    let lx = d * frameLeft
                    let rx = size.width - d * (size.width - frameRight)
                    var cb = Path()
                    cb.move(to: CGPoint(x: lx, y: y))
                    cb.addLine(to: CGPoint(x: rx, y: y))
                    ctx.stroke(cb, with: .color(Color(hex: "#170F0A")), lineWidth: (1.2 - d * 0.6) * 14)
                    ctx.stroke(cb, with: .color(Color(hex: "#784E2C").opacity(0.24 * flicker)), lineWidth: 0.9)
                }

                // 2. LEFT & RIGHT ANGLED CORRIDOR WALLS (slightly darker than doors so Conan doors pop clearly!)
                var leftWall = Path()
                leftWall.move(to: tl); leftWall.addLine(to: itl); leftWall.addLine(to: ibl); leftWall.addLine(to: bl); leftWall.closeSubpath()
                ctx.fill(leftWall, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#080609"), Color(hex: "#150F0B"), Color(hex: "#1F150F")]),
                    startPoint: CGPoint(x: 0, y: size.height * 0.5),
                    endPoint: CGPoint(x: frameLeft, y: size.height * 0.5)
                ))

                var rightWall = Path()
                rightWall.move(to: tr); rightWall.addLine(to: itr); rightWall.addLine(to: ibr); rightWall.addLine(to: br); rightWall.closeSubpath()
                ctx.fill(rightWall, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#080609"), Color(hex: "#150F0B"), Color(hex: "#1F150F")]),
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
                    ctx.stroke(rail, with: .color(Color(hex: "#0C0806")), lineWidth: 5)
                    ctx.stroke(rail, with: .color(Color(hex: "#8F6036").opacity(0.26 * flicker)), lineWidth: 0.9)

                    for d in [0.22, 0.54, 0.80] as [CGFloat] {
                        let px = nearTop.x + (farTop.x - nearTop.x) * d
                        let pyTop = nearTop.y + (farTop.y - nearTop.y) * d
                        let pyBot = nearBot.y + (farBot.y - nearBot.y) * d
                        let postW = max(3, (1.15 - d * 0.65) * 12)
                        var post = Path()
                        post.move(to: CGPoint(x: px, y: pyTop))
                        post.addLine(to: CGPoint(x: px, y: pyBot))
                        ctx.stroke(post, with: .color(Color(hex: "#100A07")), lineWidth: postW)
                        let edgeX = px + (isLeft ? postW * 0.45 : -postW * 0.45)
                        var hl = Path()
                        hl.move(to: CGPoint(x: edgeX, y: pyTop))
                        hl.addLine(to: CGPoint(x: edgeX, y: pyBot))
                        ctx.stroke(hl, with: .color(Color(hex: "#D4904C").opacity(0.30 * flicker)), lineWidth: 1.0)
                    }

                    var seamBot = Path()
                    seamBot.move(to: nearBot); seamBot.addLine(to: farBot)
                    ctx.stroke(seamBot, with: .color(.black.opacity(0.88)), lineWidth: 4.5)
                    var seamTop = Path()
                    seamTop.move(to: nearTop); seamTop.addLine(to: farTop)
                    ctx.stroke(seamTop, with: .color(.black.opacity(0.82)), lineWidth: 4.0)
                }

                // 3. POLISHED DARK WOOD FLOORBOARDS
                var floorPath = Path()
                floorPath.move(to: ibl); floorPath.addLine(to: ibr); floorPath.addLine(to: br); floorPath.addLine(to: bl); floorPath.closeSubpath()
                ctx.fill(floorPath, with: .linearGradient(
                    Gradient(colors: [Color(hex: "#1B140F"), Color(hex: "#0E0A08"), Color(hex: "#040304")]),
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
                    ctx.stroke(sheen, with: .color(Color(hex: "#966E48").opacity(0.16)), lineWidth: 0.85)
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

                // Threshold seam catching subtle violet glint when peeking
                var thresh = Path()
                thresh.move(to: CGPoint(x: frameLeft + 8, y: frameBottom))
                thresh.addLine(to: CGPoint(x: frameRight - 8, y: frameBottom))
                ctx.stroke(
                    thresh,
                    with: .color(Color(hex: "#8E54E9").opacity(0.12 + peekDraft * (0.12 + violetGlint * 0.30))),
                    lineWidth: 2.0
                )
            }

            // Subtle intermittent violet glint reflection on dark floorboards when peeking wide
            if peekDraft > 0.04 {
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "#8B4CFF").opacity((0.08 + violetGlint * 0.22) * peekDraft),
                                Color(hex: "#3A1878").opacity((0.06 + violetGlint * 0.10) * peekDraft),
                                Color.clear
                            ],
                            center: .top,
                            startRadius: 4,
                            endRadius: w * 0.44
                        )
                    )
                    .frame(width: w * 0.50, height: max(150, (h - frameBottom) * 0.74))
                    .position(x: w / 2, y: frameBottom + (h - frameBottom) * 0.32)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: w, height: h)
    }

    // MARK: - 4 Wall-Mounted Japanese Andon Sconces

    private func corridorWallSconces(
        w: CGFloat,
        h: CGFloat,
        doorLeftX: CGFloat,
        doorRightX: CGFloat,
        doorTopY: CGFloat,
        doorBottomY: CGFloat,
        flicker: Double
    ) -> some View {
        let frameLeft = doorLeftX - 16
        let frameRight = doorRightX + 16
        let frameTop = doorTopY - 18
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

    // MARK: - Iconic Detective-Conan-Style High-Clarity Carved Mahogany-Walnut Double Doors

    private func vaultDoorFrame(w: CGFloat, doorW: CGFloat, doorH: CGFloat, topY: CGFloat) -> some View {
        let pillarW: CGFloat = 16
        let leftX = (w - doorW) / 2 - pillarW / 2
        let rightX = (w + doorW) / 2 + pillarW / 2
        let midY = topY + doorH / 2
        return ZStack {
            ForEach([leftX, rightX], id: \.self) { px in
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#3D2517"), Color(hex: "#28170E"), Color(hex: "#140B07")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(
                        Rectangle()
                            .stroke(Color(hex: "#9B6A42").opacity(0.42), lineWidth: 1.0)
                    )
                    .frame(width: pillarW, height: doorH + 20)
                    .position(x: px, y: midY)
            }
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#462B1B"), Color(hex: "#24150D")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Rectangle()
                        .stroke(Color(hex: "#9B6A42").opacity(0.45), lineWidth: 1.0)
                )
                .frame(width: doorW + pillarW * 2 + 12, height: 18)
                .position(x: w / 2, y: topY - 9)
        }
    }

    private func vaultDoorLeaf(isLeft: Bool, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            // Crisp, unmistakably readable Detective-Conan-style warm mahogany-walnut timber
            LinearGradient(
                colors: isLeft
                    ? [Color(hex: "#4D2F1E"), Color(hex: "#69422A"), Color(hex: "#452A1A")]
                    : [Color(hex: "#452A1A"), Color(hex: "#613C26"), Color(hex: "#3B2315")],
                startPoint: .leading,
                endPoint: .trailing
            )

            Canvas { ctx, size in
                // Subtle natural wood grain across the door leaf
                for g in 0..<24 {
                    let gx = size.width * CGFloat((g * 37 + (isLeft ? 5 : 19)) % 100) / 100.0
                    var gp = Path()
                    gp.move(to: CGPoint(x: gx, y: 0))
                    gp.addCurve(
                        to: CGPoint(x: gx + (g % 2 == 0 ? 3.2 : -3.2), y: size.height),
                        control1: CGPoint(x: gx + 3.8, y: size.height * 0.33),
                        control2: CGPoint(x: gx - 3.8, y: size.height * 0.66)
                    )
                    ctx.stroke(gp, with: .color(Color(hex: "#24130A").opacity(0.24)), lineWidth: 0.9)
                }

                // Vertical timber plank join lines
                let plankCount = 3
                for i in 1..<plankCount {
                    let x = size.width * CGFloat(i) / CGFloat(plankCount)
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(p, with: .color(Color(hex: "#1B0E07").opacity(0.55)), lineWidth: 1.2)
                    var hl = Path()
                    hl.move(to: CGPoint(x: x + 1.1, y: 0)); hl.addLine(to: CGPoint(x: x + 1.1, y: size.height))
                    ctx.stroke(hl, with: .color(Color(hex: "#A8744B").opacity(0.28)), lineWidth: 0.8)
                }

                // Classic Detective Conan Carved Recessed Panels (Upper Tall Panel + Lower Panel)
                let padX: CGFloat = 12.0
                let upperPanel = CGRect(
                    x: padX,
                    y: size.height * 0.09,
                    width: size.width - padX * 2,
                    height: size.height * 0.44
                )
                let lowerPanel = CGRect(
                    x: padX,
                    y: size.height * 0.60,
                    width: size.width - padX * 2,
                    height: size.height * 0.29
                )

                for panel in [upperPanel, lowerPanel] {
                    // Recessed dark wood panel interior
                    ctx.fill(
                        Path(roundedRect: panel, cornerRadius: 2.5),
                        with: .linearGradient(
                            Gradient(colors: [Color(hex: "#362013"), Color(hex: "#4C2E1C"), Color(hex: "#2F1B10")]),
                            startPoint: CGPoint(x: panel.minX, y: panel.minY),
                            endPoint: CGPoint(x: panel.maxX, y: panel.maxY)
                        )
                    )

                    // Deep recessed shadow groove
                    ctx.stroke(
                        Path(roundedRect: panel, cornerRadius: 2.5),
                        with: .color(Color(hex: "#140A05").opacity(0.88)),
                        lineWidth: 2.6
                    )

                    // Crisp outer bevel highlight so every carved panel pops unmistakably!
                    let outerBevel = panel.insetBy(dx: -2.2, dy: -2.2)
                    ctx.stroke(
                        Path(roundedRect: outerBevel, cornerRadius: 3.2),
                        with: .color(Color(hex: "#B57F52").opacity(0.58)),
                        lineWidth: 1.2
                    )

                    // Inner raised tablet frame (signature classic mystery-door detail)
                    let innerTablet = panel.insetBy(dx: 6.0, dy: 6.5)
                    ctx.stroke(
                        Path(roundedRect: innerTablet, cornerRadius: 1.5),
                        with: .color(Color(hex: "#9E6B42").opacity(0.46)),
                        lineWidth: 1.0
                    )
                    ctx.stroke(
                        Path(roundedRect: innerTablet.insetBy(dx: 1.2, dy: 1.2), cornerRadius: 1.2),
                        with: .color(Color(hex: "#190D07").opacity(0.62)),
                        lineWidth: 1.0
                    )
                }

                // Heavy horizontal lock rail divider between upper & lower panels
                let railY: CGFloat = size.height * 0.565
                var railShadow = Path()
                railShadow.move(to: CGPoint(x: 4, y: railY))
                railShadow.addLine(to: CGPoint(x: size.width - 4, y: railY))
                ctx.stroke(railShadow, with: .color(Color(hex: "#1A0E07").opacity(0.62)), lineWidth: 2.0)

                // Dark wrought-iron hinge straps with bright metallic rim & studs
                let strapYs: [CGFloat] = [size.height * 0.14, size.height * 0.85]
                let strapW = size.width * 0.40
                let strapH: CGFloat = 14
                for sy in strapYs {
                    let sx = isLeft ? 0 : (size.width - strapW)
                    let rect = CGRect(x: sx, y: sy - strapH / 2, width: strapW, height: strapH)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 2.5), with: .color(Color(hex: "#1A1513")))
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: 2.5), with: .color(Color(hex: "#9E7852").opacity(0.65)), lineWidth: 0.9)
                    for r in 0..<3 {
                        let rx = sx + 7 + CGFloat(r) * (strapW - 16) / 2.0
                        let dot = CGRect(x: rx - 1.9, y: sy - 1.9, width: 3.8, height: 3.8)
                        ctx.fill(Path(ellipseIn: dot), with: .color(Color(hex: "#B89362")))
                    }
                }

                // Crisp center-seam bevel highlight so the two door leaves separate cleanly!
                let seamX: CGFloat = isLeft ? (size.width - 1.6) : 1.6
                var seamHL = Path()
                seamHL.move(to: CGPoint(x: seamX, y: 2))
                seamHL.addLine(to: CGPoint(x: seamX, y: size.height - 2))
                ctx.stroke(seamHL, with: .color(Color(hex: "#C48D5C").opacity(0.55)), lineWidth: 1.2)

                let frameRect = CGRect(x: 0.6, y: 0.6, width: size.width - 1.2, height: size.height - 1.2)
                ctx.stroke(Path(frameRect), with: .color(Color(hex: "#140B06")), lineWidth: 2.2)
            }

            // Warm overhead/lantern lighting wash so door wood color stays rich & clearly visible
            RadialGradient(
                colors: [
                    Color(hex: "#FFC47A").opacity(0.18 * physics.flameFlicker),
                    Color.clear
                ],
                center: UnitPoint(x: isLeft ? 0.62 : 0.38, y: 0.38),
                startRadius: 8,
                endRadius: width * 1.45
            )
            .allowsHitTesting(false)

            // Live moving warm vermilion-amber light cast by swinging Chōchin lantern onto left door
            if isLeft {
                RadialGradient(
                    colors: [
                        Color(hex: "#FF7235").opacity(0.32 * physics.flameFlicker),
                        Color(hex: "#D9661E").opacity(0.12 * physics.flameFlicker),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.22 + CGFloat(physics.lanternAngle) * 0.008, y: 0.16),
                    startRadius: 6,
                    endRadius: width * 1.55
                )
                .allowsHitTesting(false)
            }

            // Prominent Antique Brass Ring Handles (Classic Conan Mystery Door Hardware!)
            let handleOffsetX: CGFloat = isLeft ? (width / 2 - 19) : -(width / 2 - 19)
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#E6C273"), Color(hex: "#8F6528"), Color(hex: "#3D290E")],
                            startPoint: UnitPoint(x: 0.2 + physics.tiltX * 0.3, y: 0.1),
                            endPoint: UnitPoint(x: 0.8 + physics.tiltX * 0.3, y: 0.9)
                        )
                    )
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Color(hex: "#F5DC9B").opacity(0.68), lineWidth: 1.0))
                    .shadow(color: .black.opacity(0.78), radius: 3.5, y: 2.5)

                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [Color(hex: "#F7DF9C"), Color(hex: "#9E722E")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2.7
                    )
                    .frame(width: 13.5, height: 13.5)
                    .offset(y: 6.5)
            }
            .offset(x: handleOffsetX, y: 12)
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
                    Gradient(colors: [Color(hex: "#523D1E"), Color(hex: "#A8874C"), Color(hex: "#523D1E")]),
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
                            colors: [Color(hex: "#E6C474"), Color(hex: "#8F6A2C"), Color(hex: "#38260E")],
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
            }
            .frame(width: 44, height: 58)

            RoundedRectangle(cornerRadius: 2).fill(Color(hex: "#100A08")).frame(width: 18, height: 4.5)
            Rectangle().fill(Color(hex: "#7A1F18")).frame(width: 2.2, height: 12)
        }
        .rotationEffect(.degrees(physics.lanternAngle), anchor: .top)
        .position(x: x, y: topY + 51)
        .allowsHitTesting(false)
    }

    private func spiritDustMotes(w: CGFloat, h: CGFloat, time: Double, draftBoost: Double) -> some View {
        Canvas { ctx, size in
            let count = 20
            for i in 0..<count {
                let seed = Double(i) * 1.91 + 0.4
                let speed = 0.045 + Double(i % 5) * 0.015 + draftBoost * 0.03
                let rawY = (time * speed + seed).truncatingRemainder(dividingBy: 1.0)
                let y = size.height * (1.0 - CGFloat(rawY))
                let baseX = size.width * CGFloat(((i * 37) % 86 + 7)) / 100.0
                let sway = CGFloat(sin(time * (0.8 + Double(i % 3) * 0.35) + seed) * (12.0 + draftBoost * 10.0))
                let x = baseX + sway
                let r = CGFloat(1.0 + Double(i % 3) * 0.6)
                let alpha = sin(rawY * Double.pi) * (0.28 + Double(i % 4) * 0.08)
                let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                let isCenter = abs(baseX - size.width * 0.5) < size.width * 0.24
                let color = isCenter ? Color(hex: "#B98BFF") : Color(hex: "#F5C47A")
                ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
            }
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
    }
}
