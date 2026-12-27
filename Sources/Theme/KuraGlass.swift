import SwiftUI
import UIKit

enum KuraPalette {
    static let accent = Color(hex: "#EA580C")
    static let accentSoft = Color(hex: "#FB923C")
    static let toriiRed = Color(hex: "#E1432A")
    static let lanternGold = Color(hex: "#F59E0B")
    static let moonGold = Color(hex: "#FBBF24")
    // Warm Sumi Ink & Hinoki Cedar (Dark) + Warm Washi Paper & Rice White (Light)
    static let darkCanvas = Color(hex: "#141210")
    static let darkCard = Color(hex: "#1F1B18")
    static let darkCardElevated = Color(hex: "#292420")
    static let lightCanvas = Color(hex: "#F6F1E7")
    static let lightCard = Color(hex: "#FFFDF9")

    static let orangeGradient = LinearGradient(
        colors: [Color(hex: "#F97316"), Color(hex: "#EA580C")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func accentGradient(_ accent: Color) -> LinearGradient {
        LinearGradient(
            colors: [accent.opacity(0.95), accent],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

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

    static func hairline(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#E6C79C").opacity(0.11) : Color(hex: "#6B4E37").opacity(0.11)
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

            var topBeam = Path()
            topBeam.move(to: CGPoint(x: w * 0.06, y: h * 0.22))
            topBeam.addQuadCurve(
                to: CGPoint(x: w * 0.94, y: h * 0.22),
                control: CGPoint(x: w * 0.50, y: h * 0.30)
            )
            ctx.stroke(topBeam, with: .color(color), style: StrokeStyle(lineWidth: stroke * 1.15, lineCap: .round))

            var subBeam = Path()
            subBeam.move(to: CGPoint(x: w * 0.16, y: h * 0.42))
            subBeam.addLine(to: CGPoint(x: w * 0.84, y: h * 0.42))
            ctx.stroke(subBeam, with: .color(color), style: StrokeStyle(lineWidth: stroke * 0.92, lineCap: .round))

            var centerStrut = Path()
            centerStrut.move(to: CGPoint(x: w * 0.50, y: h * 0.25))
            centerStrut.addLine(to: CGPoint(x: w * 0.50, y: h * 0.42))
            ctx.stroke(centerStrut, with: .color(color), style: StrokeStyle(lineWidth: stroke * 0.85, lineCap: .round))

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

/// Full Kura emblem: golden full moon behind vermilion curved Torii gate.
struct KuraToriiMoonEmblem: View {
    var size: CGFloat = 104

    var body: some View {
        ZStack {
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

            KuraToriiMark(size: size * 0.64, color: KuraPalette.toriiRed)
                .offset(y: size * 0.05)
                .shadow(color: Color.black.opacity(0.45), radius: 4, y: 2)
        }
        .accessibilityHidden(true)
    }
}

/// Clean Washi & Cedar Minimal background canvas (Light #F6F3EC, Dark #111214).
struct KuraAmbientBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        KuraPalette.canvas(for: scheme)
            .ignoresSafeArea()
    }
}

/// Real Apple iOS 26 Liquid Glass Top Header Bar with GlassEffectContainer:
/// [Torii Kura ●]  ...  [Sync] [? Guide] [Eye] [+ บันทึก]
struct KuraTopHeaderBar: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var subtitle: String? = nil
    var primaryTitle: String? = nil
    var primaryIcon: String = "plus"
    var onPrimaryAction: (() -> Void)? = nil
    var extraIcon: String? = nil
    var onExtraAction: (() -> Void)? = nil
    var showGuideButton: Bool = true

    @State private var showGuideSheet: Bool = false

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 8) {
                    headerRow
                }
            } else {
                headerRow
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(
            KuraPalette.canvas(for: scheme)
                .ignoresSafeArea(edges: .top)
        )
        .overlay(alignment: .bottom) {
            Divider().opacity(0.35)
        }
        .zIndex(2)
        .sheet(isPresented: $showGuideSheet) {
            KuraGuideSheet()
                .environmentObject(store)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 7) {
            // Clean Brand Mark (no background pill) + Page Title
            HStack(spacing: 8) {
                if subtitle == nil {
                    KuraToriiMark(size: 23, color: KuraPalette.toriiRed)
                }
                Text(subtitle ?? "Kura")
                    .font(store.appFont(size: subtitle == nil ? 22 : 20, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if subtitle == nil && store.hasCloudSync {
                    Circle()
                        .fill(store.isSyncing ? Color.orange : Color(hex: "#10B981"))
                        .frame(width: 7, height: 7)
                }
            }

            Spacer(minLength: 4)

            if store.hasCloudSync {
                Button {
                    Task { await store.pullFromGoogleSheet() }
                } label: {
                    Image(systemName: store.isSyncing ? "arrow.triangle.2.circlepath" : "arrow.clockwise")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.isThai ? "ซิงก์ข้อมูล" : "Sync")
            }

            if showGuideButton {
                Button {
                    showGuideSheet = true
                } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.isThai ? "คู่มือ" : "Guide")
            }

            if let extraIcon, let onExtraAction {
                Button(action: onExtraAction) {
                    Image(systemName: extraIcon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)
            }

            Button {
                store.togglePrivacy()
            } label: {
                Image(systemName: store.state.privacy ? "eye.slash" : "eye")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(store.state.privacy ? store.accentColor : Color.primary)
                    .frame(width: 36, height: 36)
                    .kuraLiquidCircle(interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.isThai ? "ซ่อนหรือแสดงยอดเงิน" : "Toggle privacy")

            if let onPrimaryAction {
                Button(action: onPrimaryAction) {
                    HStack(spacing: 4) {
                        Image(systemName: primaryIcon)
                            .font(.system(size: 13, weight: .bold))
                        if let primaryTitle {
                            Text(primaryTitle)
                                .font(store.appFont(size: 14, weight: .bold))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, primaryTitle == nil ? 11 : 14)
                    .padding(.vertical, 9)
                    .kuraLiquidCapsule(tint: store.accentColor, interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Authentic Apple iOS 26 Native Segmented Control (refractive Liquid Glass sliding pill lens).
struct KuraSegmentedPill<SelectionValue: Hashable>: View {
    @Binding var selection: SelectionValue
    let items: [(value: SelectionValue, label: String, icon: String?)]

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Text(item.label).tag(item.value)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

/// Clean Washi & Cedar Minimal Card Surface (crisp white in Light, calm charcoal in Dark).
struct KuraAdaptiveGlassModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    var cornerRadius: CGFloat
    var tint: Color?
    var interactive: Bool
    var borderColor: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(
                shape.fill(KuraPalette.card(for: scheme))
            )
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(borderColor ?? KuraPalette.hairline(for: scheme), lineWidth: 0.85)
            )
            .shadow(
                color: scheme == .dark ? Color.clear : Color.black.opacity(0.035),
                radius: 8,
                x: 0,
                y: 2
            )
    }
}

extension View {
    /// Adaptive Liquid Glass card that follows user's glass opacity setting ("clear" / "balanced" / "solid").
    func kuraCardGlass(cornerRadius: CGFloat = 22, tint: Color? = nil, interactive: Bool = false, borderColor: Color? = nil) -> some View {
        self.modifier(KuraAdaptiveGlassModifier(cornerRadius: cornerRadius, tint: tint, interactive: interactive, borderColor: borderColor))
    }

    /// Deep Kura washi card surface (kept for backwards compatibility where solid contrast is needed).
    func kuraWashiCard(cornerRadius: CGFloat = 20, borderColor: Color? = nil, scheme: ColorScheme) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(
                shape.fill(scheme == .dark ? Color(hex: "#161210").opacity(0.94) : Color(hex: "#FAF7F2").opacity(0.96))
            )
            .overlay(
                shape.strokeBorder(borderColor ?? KuraPalette.hairline(for: scheme), lineWidth: 1)
            )
    }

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
                self
                    .glassEffect(.regular.tint(tint), in: Capsule())
                    .contentShape(Capsule())
            } else {
                self
                    .glassEffect(.regular, in: Capsule())
                    .contentShape(Capsule())
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.26), lineWidth: 1)
                )
                .contentShape(Capsule())
        }
    }

    @ViewBuilder
    func kuraLiquidCircle(tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self
                    .glassEffect(.regular.tint(tint), in: Circle())
                    .contentShape(Circle())
            } else {
                self
                    .glassEffect(.regular, in: Circle())
                    .contentShape(Circle())
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                )
                .contentShape(Circle())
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

/// Interactive Guide Sheet opened from the `?` button in header or Settings.
struct KuraGuideSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    guideRow(
                        icon: "hand.tap.fill",
                        color: store.accentColor,
                        title: store.isThai ? "แตะการ์ดเพื่อแก้ไขได้ทันที" : "Tap Anywhere to Edit",
                        detail: store.isThai
                            ? "แตะที่รายการธุรกรรม บิล ของอยากได้ หนี้สิน หรือพอร์ต เพื่อเปิดหน้าแก้ไขหรือจัดการด่วนได้ทันที พร้อมปุ่มดินสอ/ถังขยะด้านข้าง"
                            : "Tap any transaction, bill, shopping item, debt, or DCA record to edit or act immediately, or use the inline pencil/trash buttons."
                    )
                    guideRow(
                        icon: "gauge.with.dots.needle.67percent",
                        color: .green,
                        title: store.isThai ? "ใช้ได้ปลอดภัย (Safe-to-Spend)" : "Safe-to-Spend Calculator",
                        detail: store.isThai
                            ? "แตะแถบ 'ใช้ได้ปลอดภัย' ในการ์ดยอดเงินรวม เพื่อเลือกโหมดคำนวณ 5 แบบ หักบิลอัตโนมัติ กันเงินสำรอง และเลือกกระเป๋าที่จะนำมาคำนวณ"
                            : "Tap the Safe-to-Spend pill on the hero card to choose from 5 modes, auto-deduct unpaid bills, set a reserve, and pick included pockets."
                    )
                    guideRow(
                        icon: "eye.slash.fill",
                        color: .indigo,
                        title: store.isThai ? "ซ่อนยอดเงินไว (Double-Tap)" : "Quick Privacy Hide",
                        detail: store.isThai
                            ? "แตะสองครั้งที่การ์ดยอดเงินรวม หรือกดไอคอนรูปตาบนหัวเว็บ/บนการ์ดกระเป๋า เพื่อซ่อนหรือแสดงตัวเลขได้ทันที"
                            : "Double-tap the hero balance card or tap the eye icon in the header or on any pocket card to mask balances."
                    )
                    guideRow(
                        icon: "arrow.uturn.backward.circle.fill",
                        color: .orange,
                        title: store.isThai ? "Undo 5 วินาทีเมื่อลบรายการ" : "5-Second Undo Toast",
                        detail: store.isThai
                            ? "เมื่อลบรายการธุรกรรม จะมีแถบ Undo ลอยขึ้นมา 5 วินาที กดเพื่อกู้คืนรายการพร้อมยอดเงินกระเป๋ากลับมาทันที"
                            : "Deleting a transaction shows a floating 5-second Undo toast to restore both the record and pocket balance."
                    )
                    guideRow(
                        icon: "icloud.and.arrow.down.fill",
                        color: .cyan,
                        title: store.isThai ? "Safe Sheet Sync" : "Safe Sheet Sync",
                        detail: store.isThai
                            ? "ซิงก์ตรงกับ Google Sheet เดียวกับ Kura Web v4 โดยจะดึงข้อมูลล่าสุดก่อนส่งขึ้นเสมอเพื่อป้องกันข้อมูลทับกัน"
                            : "Syncs directly with the same Google Sheet as Kura Web v4, always hydrating before pushing to protect your rows."
                    )
                }
                .padding(16)
            }
            .background(KuraAmbientBackdrop())
            .navigationTitle(store.isThai ? "คู่มือการใช้งาน Kura" : "Kura User Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "ปิด" : "Done") { dismiss() }
                }
            }
        }
    }

    private func guideRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kuraCardGlass(cornerRadius: 18)
    }
}

/// Complete 5-Mode Safe-to-Spend Settings Sheet matching Kura Web v4.
struct KuraSafeToSpendSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: String = "eom"
    @State private var customDays: Int = 14
    @State private var payday: Int = 25
    @State private var targetDate: Date = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var deductBills: Bool = true
    @State private var reserveText: String = "0"
    @State private var unit: String = "day"
    @State private var selectedPocketIds: Set<String> = []

    private var previewDays: Int {
        switch mode {
        case "custom":
            return max(1, customDays)
        case "payday":
            return KuraDateHelper.daysUntilPayday(payday)
        case "eow":
            return KuraDateHelper.daysRemainingInWeek()
        case "weekly":
            return 7
        case "target_date":
            return KuraDateHelper.daysUntilTargetISO(KuraDateHelper.isoString(from: targetDate))
        default:
            return KuraDateHelper.daysRemainingInMonth()
        }
    }

    private var previewPool: Double {
        let base: Double
        if !selectedPocketIds.isEmpty {
            base = store.visiblePockets.filter { selectedPocketIds.contains($0.id) }.reduce(0) { $0 + $1.balance }
        } else {
            let spendingPockets = store.visiblePockets.filter { ($0.goalTarget ?? 0) <= 0 && $0.role != "goal" }
            base = spendingPockets.isEmpty ? store.totalBalance : spendingPockets.reduce(0) { $0 + $1.balance }
        }
        let billDeduction = deductBills ? store.unpaidMonthlyBillsTotal : 0
        let reserve = max(0, Double(reserveText.replacingOccurrences(of: ",", with: "")) ?? 0)
        return max(0, base - billDeduction - reserve)
    }

    private var previewAmount: Double {
        let daily = previewPool / Double(max(1, previewDays))
        return unit == "week" ? min(previewPool, daily * 7.0) : daily
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(store.isThai ? "ตัวอย่างผลลัพธ์" : "Live Preview") {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.isThai ? "ใช้ได้ปลอดภัย" : "Safe to Spend")
                                .font(store.appFont(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Text(store.isThai ? "คำนวณจาก \(previewDays) วัน" : "Calculated over \(previewDays)d")
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(KuraDateHelper.formatMoney(previewAmount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(store.appFont(size: 20, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(store.accentColor)
                            Text(unit == "week" ? (store.isThai ? "/ สัปดาห์" : "/ wk") : (store.isThai ? "/ วัน" : "/ day"))
                                .font(store.appFont(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section(store.isThai ? "โหมดคำนวณจำนวนวัน" : "Calculation Mode") {
                    Picker(store.isThai ? "โหมด" : "Mode", selection: $mode) {
                        Text(store.isThai ? "ถึงสิ้นเดือน" : "Until End of Month").tag("eom")
                        Text(store.isThai ? "ถึงสิ้นสัปดาห์ (เหลือ \(KuraDateHelper.daysRemainingInWeek()) วัน)" : "Until End of Week (\(KuraDateHelper.daysRemainingInWeek())d)").tag("eow")
                        Text(store.isThai ? "รายสัปดาห์ (คงที่ 7 วัน)" : "Weekly (Fixed 7 Days)").tag("weekly")
                        Text(store.isThai ? "ถึงวันเงินเดือนออก" : "Until Payday").tag("payday")
                        Text(store.isThai ? "กำหนดวันเอง" : "Custom Days").tag("custom")
                        Text(store.isThai ? "ถึงวันที่กำหนด" : "Until Target Date").tag("target_date")
                    }

                    if mode == "custom" {
                        Stepper(
                            store.isThai ? "จำนวนวัน: \(customDays) วัน" : "Days: \(customDays)",
                            value: $customDays,
                            in: 1...365
                        )
                    } else if mode == "payday" {
                        Stepper(
                            store.isThai ? "วันเงินเดือนออก: วันที่ \(payday)" : "Payday: Day \(payday)",
                            value: $payday,
                            in: 1...31
                        )
                    } else if mode == "target_date" {
                        DatePicker(
                            store.isThai ? "วันที่เป้าหมาย" : "Target Date",
                            selection: $targetDate,
                            displayedComponents: .date
                        )
                        .environment(\.locale, Locale(identifier: store.isThai ? "th_TH" : "en_US"))
                        .environment(\.calendar, Calendar(identifier: (store.isThai && store.useBuddhistEra) ? .buddhist : .gregorian))
                    }
                }

                Section(store.isThai ? "การหักลบและหน่วยแสดงผล" : "Deductions & Unit") {
                    Toggle(store.isThai ? "หักบิลรายเดือนที่ยังไม่จ่ายอัตโนมัติ" : "Deduct unpaid monthly bills", isOn: $deductBills)
                    HStack {
                        Text(store.isThai ? "กันเงินสำรองไว้" : "Reserve buffer")
                        Spacer()
                        TextField("0", text: $reserveText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                    Picker(store.isThai ? "หน่วยแสดงผล" : "Display Unit", selection: $unit) {
                        Text(store.isThai ? "ต่อวัน (/ วัน)" : "Per Day").tag("day")
                        Text(store.isThai ? "ต่อสัปดาห์ (/ สัปดาห์)" : "Per Week").tag("week")
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    if store.visiblePockets.isEmpty {
                        Text(store.isThai ? "ยังไม่มีกระเป๋าเงิน" : "No pockets available")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.visiblePockets) { p in
                            let isIncluded = selectedPocketIds.contains(p.id)
                            Button {
                                if isIncluded {
                                    selectedPocketIds.remove(p.id)
                                } else {
                                    selectedPocketIds.insert(p.id)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: isIncluded ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isIncluded ? Color(hex: p.color) : Color.secondary)
                                    Text(p.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text(KuraDateHelper.formatMoney(p.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text(store.isThai ? "กระเป๋าที่นำมาคำนวณ (ไม่เลือก = ทุกกระเป๋าทั่วไป)" : "Included Pockets (none = all non-goal)")
                }
            }
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationTitle(store.isThai ? "ตั้งค่าใช้ได้ปลอดภัย" : "Safe-to-Spend Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        var cfg = store.safeToSpendConfig
                        cfg.mode = mode
                        cfg.customDays = customDays
                        cfg.payday = payday
                        cfg.targetDate = KuraDateHelper.isoString(from: targetDate)
                        cfg.deductBills = deductBills
                        cfg.reserveAmount = Double(reserveText.replacingOccurrences(of: ",", with: "")) ?? 0
                        cfg.unit = unit
                        cfg.selectedPocketIds = Array(selectedPocketIds)
                        store.safeToSpendConfig = cfg
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                let cfg = store.safeToSpendConfig
                mode = cfg.mode
                customDays = max(1, cfg.customDays)
                payday = min(31, max(1, cfg.payday))
                if !cfg.targetDate.isEmpty {
                    targetDate = KuraDateHelper.date(from: cfg.targetDate)
                }
                deductBills = cfg.deductBills
                reserveText = cfg.reserveAmount > 0 ? String(format: "%.0f", cfg.reserveAmount) : "0"
                unit = cfg.unit
                selectedPocketIds = Set(cfg.selectedPocketIds)
            }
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


/// Staggered Per-Character 3D Split-Flap Privacy Text:
/// Flips each character up one-by-one along the X-axis into • dots when hidden,
/// and flips them back down one-by-one when revealed.
struct KuraFlipPrivacyText: View {
    let text: String
    let isHidden: Bool
    let font: Font
    var color: Color = .primary

    var body: some View {
        let chars = Array(text)
        HStack(spacing: 0) {
            ForEach(Array(chars.enumerated()), id: \.offset) { idx, ch in
                let delay = Double(idx) * 0.032
                let maskedGlyph: String = (ch == "," || ch == "." || ch == " ") ? String(ch) : "•"
                ZStack {
                    Text(String(ch))
                        .font(font)
                        .monospacedDigit()
                        .foregroundStyle(color)
                        .rotation3DEffect(
                            .degrees(isHidden ? 90 : 0),
                            axis: (x: 1, y: 0, z: 0),
                            anchor: .center,
                            perspective: 0.55
                        )
                        .opacity(isHidden ? 0 : 1)

                    Text(maskedGlyph)
                        .font(font)
                        .monospacedDigit()
                        .foregroundStyle(color.opacity(0.82))
                        .rotation3DEffect(
                            .degrees(isHidden ? 0 : -90),
                            axis: (x: 1, y: 0, z: 0),
                            anchor: .center,
                            perspective: 0.55
                        )
                        .opacity(isHidden ? 1 : 0)
                }
                .animation(.spring(response: 0.34, dampingFraction: 0.78).delay(delay), value: isHidden)
            }
        }
    }
}

/// Custom #Tag Manager Sheet (create, color-code, edit, and delete custom #tags).
struct TagManagerSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @State private var newName: String = ""
    @State private var selectedColorHex: String = "#EA580C"
    @State private var editingTag: KuraCustomTag? = nil
    @State private var pendingDeleteTag: KuraCustomTag? = nil

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    // Add / Edit Tag Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text(editingTag == nil
                             ? (store.isThai ? "สร้าง #แท็กใหม่" : "Create New #Tag")
                             : (store.isThai ? "แก้ไข #แท็ก" : "Edit #Tag"))
                            .font(store.appFont(size: 14, weight: .bold))
                            .foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            Text("#")
                                .font(store.appFont(size: 18, weight: .bold))
                                .foregroundStyle(Color(hex: selectedColorHex))
                            TextField(store.isThai ? "เช่น รอแม่โอน, ทริปญี่ปุ่น, ค่าของขวัญ" : "e.g. reimburse, trip, gift", text: $newName)
                                .font(store.appFont(size: 15, weight: .medium))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(KuraPalette.canvas(for: scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(KuraPalette.hairline(for: scheme), lineWidth: 1)
                        )

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                            ForEach(KuraPalette.colorSwatches, id: \.self) { hex in
                                Button {
                                    selectedColorHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 30, height: 30)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color.white, lineWidth: selectedColorHex.uppercased() == hex.uppercased() ? 2.8 : 0)
                                        )
                                        .frame(width: 38, height: 38)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 10) {
                            if editingTag != nil {
                                Button {
                                    editingTag = nil
                                    newName = ""
                                } label: {
                                    Text(store.isThai ? "ยกเลิกแก้ไข" : "Cancel")
                                        .font(store.appFont(size: 13, weight: .semibold))
                                        .foregroundStyle(Color.secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(KuraPalette.canvas(for: scheme), in: Capsule())
                                        .overlay(Capsule().strokeBorder(KuraPalette.hairline(for: scheme), lineWidth: 1))
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }

                            let isTagInputEmpty = newName.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "").isEmpty
                            Button {
                                let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
                                guard !clean.isEmpty else { return }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                if let ed = editingTag {
                                    store.updateCustomTag(id: ed.id, name: clean, colorHex: selectedColorHex)
                                    editingTag = nil
                                } else {
                                    store.addCustomTag(name: clean, colorHex: selectedColorHex)
                                }
                                newName = ""
                            } label: {
                                Text(editingTag == nil
                                     ? (store.isThai ? "+ เพิ่มแท็ก" : "+ Add Tag")
                                     : (store.isThai ? "บันทึกการแก้ไข" : "Save Tag"))
                                    .font(store.appFont(size: 14, weight: .bold))
                                    .foregroundStyle(Color.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(hex: selectedColorHex).opacity(isTagInputEmpty ? 0.42 : 1.0), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(isTagInputEmpty)
                        }
                    }
                    .padding(16)
                    .kuraCardGlass(cornerRadius: 20)

                    // Saved Custom Tags List
                    VStack(alignment: .leading, spacing: 10) {
                        Text(store.isThai ? "แท็กที่ตั้งค่าไว้ (\(store.customTags.count))" : "Saved Tags (\(store.customTags.count))")
                            .font(store.appFont(size: 15, weight: .bold))

                        if store.customTags.isEmpty {
                            Text(store.isThai
                                 ? "ยังไม่มีแท็กที่สร้างเอง เพิ่มด้านบนแล้วแตะเลือกใช้ในหน้าบันทึกรายการได้ทันที"
                                 : "No custom tags yet. Add one above to tap-insert it while logging.")
                                .font(store.appFont(size: 13, weight: .regular))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .kuraCardGlass(cornerRadius: 18)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(store.customTags.enumerated()), id: \.element.id) { idx, tag in
                                    HStack(spacing: 10) {
                                        Circle()
                                            .fill(Color(hex: tag.colorHex))
                                            .frame(width: 10, height: 10)
                                        Text(tag.hashtag)
                                            .font(store.appFont(size: 14, weight: .semibold))
                                        Spacer()
                                        Button {
                                            editingTag = tag
                                            newName = tag.name
                                            selectedColorHex = tag.colorHex
                                        } label: {
                                            Image(systemName: "square.and.pencil")
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 34, height: 34)
                                                .background(KuraPalette.canvas(for: scheme), in: Circle())
                                        }
                                        .buttonStyle(.plain)

                                        Button(role: .destructive) {
                                            pendingDeleteTag = tag
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundStyle(Color.red.opacity(0.85))
                                                .frame(width: 34, height: 34)
                                                .background(Color.red.opacity(0.10), in: Circle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)

                                    if idx < store.customTags.count - 1 {
                                        Divider().padding(.leading, 34)
                                    }
                                }
                            }
                            .kuraCardGlass(cornerRadius: 18)
                        }
                    }

                    // Derived tags discovered from past transaction notes (allows 1-tap hiding/deleting stuck tags!)
                    let derivedTags = store.derivedTransactionHashtags
                    if !derivedTags.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(store.isThai ? "แท็กจากรายการเก่า (\(derivedTags.count))" : "Tags from Past Transactions (\(derivedTags.count))")
                                .font(store.appFont(size: 15, weight: .bold))
                            VStack(spacing: 0) {
                                ForEach(Array(derivedTags.enumerated()), id: \.element) { idx, tag in
                                    HStack(spacing: 10) {
                                        Image(systemName: "number")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(.secondary)
                                        Text(tag)
                                            .font(store.appFont(size: 14, weight: .medium))
                                        Spacer()
                                        Button(role: .destructive) {
                                            store.hideDerivedTag(tag)
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(Color.red.opacity(0.85))
                                                .frame(width: 34, height: 34)
                                                .background(Color.red.opacity(0.10), in: Circle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)

                                    if idx < derivedTags.count - 1 {
                                        Divider().padding(.leading, 34)
                                    }
                                }
                            }
                            .kuraCardGlass(cornerRadius: 18)
                        }
                    }
                }
                .padding(16)
            }
            .background(KuraAmbientBackdrop())
            .navigationTitle(store.isThai ? "จัดการ #แท็ก" : "Tag Manager")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "เสร็จสิ้น" : "Done") { dismiss() }
                }
            }
            .alert(
                store.isThai ? "ยืนยันลบแท็ก?" : "Delete Tag?",
                isPresented: Binding(get: { pendingDeleteTag != nil }, set: { if !$0 { pendingDeleteTag = nil } })
            ) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeleteTag = nil }
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let t = pendingDeleteTag { store.deleteCustomTag(id: t.id) }
                    pendingDeleteTag = nil
                }
            } message: {
                if let t = pendingDeleteTag {
                    Text(store.isThai ? "ต้องการลบแท็ก \(t.hashtag) ใช่หรือไม่?" : "Delete tag \(t.hashtag)?")
                }
            }
        }
    }
}


// MARK: - Apple-Native Keyboard Dismissal (Tap Outside + Done Toolbar)

@MainActor
func kuraHideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Installs a non-blocking window tap recognizer so tapping anywhere outside a text field dismisses the keyboard.
final class KuraWindowKeyboardDismissController: NSObject, UIGestureRecognizerDelegate {
    static let shared = KuraWindowKeyboardDismissController()
    private weak var installedWindow: UIWindow?

    @MainActor
    func installIfNeeded() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first else {
            return
        }
        if installedWindow === window { return }
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleWindowTap))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        window.addGestureRecognizer(tap)
        installedWindow = window
    }

    @objc private func handleWindowTap() {
        Task { @MainActor in
            kuraHideKeyboard()
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var view: UIView? = touch.view
        while let current = view {
            if current is UITextField || current is UITextView || current is UISearchBar {
                return false
            }
            view = current.superview
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
}

extension View {
    func kuraKeyboardDoneToolbar(isThai: Bool) -> some View {
        self.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(isThai ? "เสร็จสิ้น" : "Done") {
                    kuraHideKeyboard()
                }
                .fontWeight(.semibold)
            }
        }
    }
}

// MARK: - Sleek iOS Disclosure Chevron & Swipe-Left-Then-Tap-to-Delete Row

struct KuraChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Color.secondary.opacity(0.45))
    }
}

/// Native Apple List styling helpers so List + .swipeActions(allowsFullSwipe: false)
/// keeps Kura's clean floating card aesthetics with 100% smooth iOS UICollectionView scrolling.
extension View {
    func kuraPlainListRow(
        insets: EdgeInsets = EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
    ) -> some View {
        self
            .listRowInsets(insets)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    func kuraGroupedCardRow(
        isFirst: Bool = false,
        isLast: Bool = false,
        cornerRadius: CGFloat = 18,
        scheme: ColorScheme,
        tint: Color? = nil
    ) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? cornerRadius : 0,
            bottomLeadingRadius: isLast ? cornerRadius : 0,
            bottomTrailingRadius: isLast ? cornerRadius : 0,
            topTrailingRadius: isFirst ? cornerRadius : 0,
            style: .continuous
        )
        return self
            .background(
                ZStack {
                    shape.fill(KuraPalette.card(for: scheme))
                    if let tint {
                        shape.fill(tint)
                    }
                }
            )
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(KuraPalette.hairline(for: scheme), lineWidth: 0.65)
            )
            .overlay(alignment: .bottom) {
                if !isLast {
                    Divider().padding(.leading, 62)
                }
            }
    }
}
