import SwiftUI

enum KuraPalette {
    static let accent = Color(hex: "#EA580C")
    static let accentSoft = Color(hex: "#FB923C")
    static let darkCanvas = Color(hex: "#0C0A0A")
    static let darkCard = Color(hex: "#211B19")
    static let darkCardElevated = Color(hex: "#2C2421")
    static let lightCanvas = Color(hex: "#EDE9E1")
    static let lightCard = Color.white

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
}

func kuraSFSymbol(for icon: String?) -> String {
    switch icon ?? "" {
    case "shield": return "shield.fill"
    case "piggy-bank": return "banknote.fill"
    case "trending-up": return "chart.line.uptrend.xyaxis"
    case "utensils": return "fork.knife"
    case "receipt": return "doc.text.fill"
    case "car": return "car.fill"
    case "sparkles": return "sparkles"
    case "shopping-bag": return "bag.fill"
    case "heart": return "heart.fill"
    case "home": return "house.fill"
    default: return "wallet.pass.fill"
    }
}
