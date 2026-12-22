import SwiftUI

enum KuraPalette {
    static let accent = Color(hex: "#EA580C")
    static let accentSoft = Color(hex: "#FB923C")
    static let toriiRed = Color(hex: "#E1432A")
    static let lanternGold = Color(hex: "#F59E0B")
    static let moonGold = Color(hex: "#FBBF24")
    static let darkCanvas = Color(hex: "#0C0A0A")
    static let darkCard = Color(hex: "#211B19")
    static let darkCardElevated = Color(hex: "#2C2421")
    static let lightCanvas = Color(hex: "#EDE9E1")
    static let lightCard = Color.white

    static let colorSwatches: [String] = [
        "#EA580C", "#E1432A", "#F59E0B", "#10B981",
        "#06B6D4", "#3B82F6", "#6366F1", "#8B5CF6",
        "#EC4899", "#F43F5E", "#84CC16", "#14B8A6"
    ]

    static let iconChoices: [(key: String, symbol: String)] = [
        ("wallet", "wallet.pass.fill"),
        ("shield", "shield.fill"),
        ("piggy-bank", "banknote.fill"),
        ("trending-up", "chart.line.uptrend.xyaxis"),
        ("utensils", "fork.knife"),
        ("shopping-bag", "bag.fill"),
        ("car", "car.fill"),
        ("credit-card", "creditcard.fill"),
        ("landmark", "building.columns.fill"),
        ("sparkles", "sparkles"),
        ("receipt", "doc.text.fill"),
        ("heart", "heart.fill")
    ]

    static func canvas(for scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCanvas : lightCanvas
    }

    static func card(for scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCard : lightCard
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (234, 88, 12)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

/// Crisp vector Torii gate emblem for the Kura Japanese-minimalist header.
struct KuraToriiMark: View {
    var size: CGFloat = 20
    var color: Color = KuraPalette.accent

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let h = sz.height
            let stroke = max(1.8, w * 0.11)

            // Top curved kasagi beam
            var topBeam = Path()
            topBeam.move(to: CGPoint(x: w * 0.06, y: h * 0.22))
            topBeam.addQuadCurve(
                to: CGPoint(x: w * 0.94, y: h * 0.22),
                control: CGPoint(x: w * 0.50, y: h * 0.30)
            )
            ctx.stroke(topBeam, with: .color(color), style: StrokeStyle(lineWidth: stroke * 1.15, lineCap: .round))

            // Secondary nuki beam
            var subBeam = Path()
            subBeam.move(to: CGPoint(x: w * 0.16, y: h * 0.42))
            subBeam.addLine(to: CGPoint(x: w * 0.84, y: h * 0.42))
            ctx.stroke(subBeam, with: .color(color), style: StrokeStyle(lineWidth: stroke * 0.92, lineCap: .round))

            // Center gakuzuka strut
            var centerStrut = Path()
            centerStrut.move(to: CGPoint(x: w * 0.50, y: h * 0.25))
            centerStrut.addLine(to: CGPoint(x: w * 0.50, y: h * 0.42))
            ctx.stroke(centerStrut, with: .color(color), style: StrokeStyle(lineWidth: stroke * 0.85, lineCap: .round))

            // Left and right hashira pillars
            var pillars = Path()
            pillars.move(to: CGPoint(x: w * 0.28, y: h * 0.26))
            pillars.addLine(to: CGPoint(x: w * 0.24, y: h * 0.90))
            pillars.move(to: CGPoint(x: w * 0.72, y: h * 0.26))
            pillars.addLine(to: CGPoint(x: w * 0.76, y: h * 0.90))
            ctx.stroke(pillars, with: .color(color), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Full Kura emblem matching the original v4 icon: golden full moon behind vermilion curved Torii gate.
struct KuraToriiMoonEmblem: View {
    var size: CGFloat = 104

    var body: some View {
        ZStack {
            // Soft outer lantern halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            KuraPalette.moonGold.opacity(0.32),
                            KuraPalette.toriiRed.opacity(0.14),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: size * 0.12,
                        endRadius: size * 0.75
                    )
                )
                .frame(width: size * 1.45, height: size * 1.45)

            // Obsidian badge
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#181414"), Color(hex: "#0A0808")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [KuraPalette.moonGold.opacity(0.45), KuraPalette.toriiRed.opacity(0.25)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                )

            // Golden full moon behind the gate
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: "#FDE68A"), KuraPalette.moonGold, Color(hex: "#D97706")],
                        center: UnitPoint(x: 0.42, y: 0.38),
                        startRadius: 2,
                        endRadius: size * 0.34
                    )
                )
                .frame(width: size * 0.56, height: size * 0.56)
                .offset(y: -size * 0.05)

            // Vermilion Torii gate silhouette in foreground
            KuraToriiMark(size: size * 0.64, color: KuraPalette.toriiRed)
                .offset(y: size * 0.05)
                .shadow(color: Color.black.opacity(0.45), radius: 4, y: 2)
        }
        .accessibilityHidden(true)
    }
}

/// Soft warm Japanese lantern & washi ambient backdrop behind scroll content.
struct KuraAmbientBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            KuraPalette.canvas(for: scheme)
            RadialGradient(
                colors: [
                    KuraPalette.accent.opacity(scheme == .dark ? 0.18 : 0.10),
                    KuraPalette.lanternGold.opacity(scheme == .dark ? 0.06 : 0.04),
                    Color.clear
                ],
                center: UnitPoint(x: 0.86, y: 0.06),
                startRadius: 10,
                endRadius: 340
            )
            RadialGradient(
                colors: [
                    KuraPalette.accentSoft.opacity(scheme == .dark ? 0.09 : 0.05),
                    Color.clear
                ],
                center: UnitPoint(x: 0.10, y: 0.42),
                startRadius: 8,
                endRadius: 280
            )
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Applies real Apple iOS 26 Liquid Glass when available, with native ultraThinMaterial fallback on iOS 18.
    @ViewBuilder
    func kuraLiquidGlass(cornerRadius: CGFloat = 24, tint: Color? = nil, interactive: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: shape)
                } else {
                    self.glassEffect(.regular.tint(tint), in: shape)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: shape)
                } else {
                    self.glassEffect(.regular, in: shape)
                }
            }
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    func kuraLiquidCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: Capsule())
                } else {
                    self.glassEffect(.regular.tint(tint), in: Capsule())
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: Capsule())
                } else {
                    self.glassEffect(.regular, in: Capsule())
                }
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.26), lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    func kuraLiquidCircle(tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: Circle())
                } else {
                    self.glassEffect(.regular.tint(tint), in: Circle())
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: Circle())
                } else {
                    self.glassEffect(.regular, in: Circle())
                }
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    func kuraGlassID(_ id: String, in namespace: Namespace.ID) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffectID(id, in: namespace)
        } else {
            self
        }
    }
}

/// Maps pocket icon keys and real Thai/English pocket names to semantic SF Symbols.
func kuraSFSymbol(for icon: String?, pocketName: String? = nil) -> String {
    if let rawName = pocketName?.lowercased(), !rawName.isEmpty {
        if rawName.contains("shopping") || rawName.contains("ช้อป") || rawName.contains("ซื้อของ") {
            return "bag.fill"
        }
        if rawName.contains("food") || rawName.contains("อาหาร") || rawName.contains("กิน") || rawName.contains("ข้าว") {
            return "fork.knife"
        }
        if rawName.contains("รถ") || rawName.contains("เดินทาง") || rawName.contains("car") || rawName.contains("travel") {
            return "car.fill"
        }
        if rawName.contains("spay") || rawName.contains("ผ่อน") || rawName.contains("บัตร") || rawName.contains("credit") {
            return "creditcard.fill"
        }
        if rawName.contains("bank") || rawName.contains("ธนาคาร") || rawName.contains("กสิกร") || rawName.contains("ttb") || rawName.contains("scb") {
            return "building.columns.fill"
        }
        if rawName.contains("interest") || rawName.contains("ดอกเบี้ย") || rawName.contains("ลงทุน") || rawName.contains("invest") || rawName.contains("dca") {
            return "chart.line.uptrend.xyaxis"
        }
        if rawName.contains("ฉุกเฉิน") || rawName.contains("emergency") || rawName.contains("สำรอง") {
            return "shield.fill"
        }
        if rawName.contains("freedom") || rawName.contains("อิสระ") {
            return "sparkles"
        }
        if rawName.contains("รายปี") || rawName.contains("รายเดือน") || rawName.contains("เก็บ") || rawName.contains("ออม") {
            return "banknote.fill"
        }
        if rawName.contains("บิล") || rawName.contains("bill") {
            return "doc.text.fill"
        }
    }

    switch icon ?? "" {
    case "shield": return "shield.fill"
    case "piggy-bank": return "banknote.fill"
    case "trending-up": return "chart.line.uptrend.xyaxis"
    case "utensils": return "fork.knife"
    case "receipt": return "doc.text.fill"
    case "car": return "car.fill"
    case "sparkles": return "sparkles"
    case "shopping-bag": return "bag.fill"
    case "credit-card": return "creditcard.fill"
    case "landmark": return "building.columns.fill"
    case "heart": return "heart.fill"
    case "home": return "house.fill"
    default: return "wallet.pass.fill"
    }
}
