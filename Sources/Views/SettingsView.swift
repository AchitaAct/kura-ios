import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    enum SubPage: Hashable {
        case main
        case account
        case appearance
        case locale
        case privacyBackup
    }

    @State private var currentPage: SubPage = .main
    @State private var showPresetsSheet: Bool = false
    @State private var showGuideSheet: Bool = false
    @State private var showImportJSONSheet: Bool = false
    @State private var importText: String = ""
    @State private var importFeedback: String = ""
    @State private var copiedFeedback: String = ""

    var body: some View {
        ZStack(alignment: .top) {
            KuraAmbientBackdrop()

            VStack(spacing: 0) {
                if currentPage == .main {
                    KuraTopHeaderBar(subtitle: store.isThai ? "ตั้งค่า" : "Settings")
                } else {
                    subPageHeader
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        switch currentPage {
                        case .main: mainSettingsPage
                        case .account: accountSubPage
                        case .appearance: appearanceSubPage
                        case .locale: localeSubPage
                        case .privacyBackup: privacyBackupSubPage
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
            }
        }
        .sheet(isPresented: $showPresetsSheet) {
            QuickPresetManagerSheet().environmentObject(store)
        }
        .sheet(isPresented: $showGuideSheet) {
            KuraGuideSheet().environmentObject(store)
        }
        .sheet(isPresented: $showImportJSONSheet) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    Text(store.isThai ? "วางข้อมูล JSON ที่สำรองไว้จาก Kura Web หรือ iOS ด้านล่าง:" : "Paste Kura JSON backup below:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $importText)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    if !importFeedback.isEmpty {
                        Text(importFeedback)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(store.accentColor)
                    }
                }
                .padding(16)
                .navigationTitle(store.isThai ? "นำเข้าข้อมูล (Import JSON)" : "Import JSON")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(store.isThai ? "ปิด" : "Close") { showImportJSONSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(store.isThai ? "นำเข้า" : "Import") {
                            let res = store.importJSONString(importText)
                            importFeedback = res.message
                            if res.ok {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                                    showImportJSONSheet = false
                                }
                            }
                        }
                        .fontWeight(.bold)
                        .disabled(importText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private var subPageHeader: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { currentPage = .main }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                    Text(store.isThai ? "กลับ" : "Back")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .kuraLiquidCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Text(subPageTitle)
                .font(.headline)
                .lineLimit(1)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var subPageTitle: String {
        switch currentPage {
        case .account: return store.isThai ? "บัญชีและการเชื่อมต่อ" : "Account & Sync"
        case .appearance: return store.isThai ? "ตกแต่งและกระจกใส" : "Appearance & Glass"
        case .locale: return store.isThai ? "ภาษา วันที่ เวลา และตัวเลข" : "Language, Date & Numbers"
        case .privacyBackup: return store.isThai ? "ความเป็นส่วนตัว & สำรองข้อมูล" : "Privacy & Backup"
        case .main: return store.isThai ? "ตั้งค่า" : "Settings"
        }
    }

    // MARK: - Main Settings Page (Exact Kura Web v4 Structure)

    private var mainSettingsPage: some View {
        VStack(spacing: 14) {
            // Sync Status Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(store.hasCloudSync ? Color.green : Color.secondary)
                        .frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.hasCloudSync
                             ? (store.isThai ? "เชื่อมต่อ Google Sheet แล้ว" : "Connected to Google Sheet")
                             : (store.isThai ? "โหมดใช้งานในเครื่อง (Offline)" : "Local Offline Mode"))
                            .font(.subheadline.weight(.bold))
                        if !store.lastSyncMessage.isEmpty {
                            Text(store.lastSyncMessage)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                }

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { currentPage = .account }
                    } label: {
                        Text(store.isThai ? "ตั้งค่าเชื่อมต่อ" : "Configure")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .kuraLiquidCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)

                    if store.hasCloudSync {
                        Button {
                            Task { await store.pullFromGoogleSheet() }
                        } label: {
                            HStack(spacing: 5) {
                                if store.isSyncing {
                                    ProgressView().scaleEffect(0.75)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                }
                                Text(store.isThai ? "ซิงก์ตอนนี้" : "Sync Now")
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .kuraLiquidCapsule(tint: store.accentColor, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(15)
            .kuraCardGlass(cornerRadius: 22)

            // Quick Theme & Font Size Toggles
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.isThai ? "ธีมสี" : "Theme")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        quickTogglePill(active: store.appearanceMode == "light", title: store.isThai ? "สว่าง" : "Light") {
                            store.appearanceMode = "light"
                        }
                        quickTogglePill(active: store.appearanceMode != "light", title: store.isThai ? "มืด" : "Dark") {
                            store.appearanceMode = "dark"
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .kuraCardGlass(cornerRadius: 18)

                VStack(alignment: .leading, spacing: 6) {
                    Text(store.isThai ? "ขนาดตัวอักษร" : "Font Size")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        quickTogglePill(active: !store.fontScaleLarge, title: store.isThai ? "ปกติ" : "Normal") {
                            store.fontScaleLarge = false
                        }
                        quickTogglePill(active: store.fontScaleLarge, title: store.isThai ? "ใหญ่" : "Large") {
                            store.fontScaleLarge = true
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .kuraCardGlass(cornerRadius: 18)
            }

            // 4 Sub-Page Menu Rows (Exact Kura Web v4)
            VStack(spacing: 0) {
                settingsNavRow(
                    icon: "icloud.fill",
                    color: .blue,
                    title: store.isThai ? "บัญชีและการเชื่อมต่อ" : "Account & Cloud Sync",
                    subtitle: store.isThai ? "GAS URL, PIN, ดึงและส่งข้อมูล Sheet" : "GAS URL, PIN, Pull & Push"
                ) { currentPage = .account }
                Divider().padding(.leading, 54)
                settingsNavRow(
                    icon: "sparkles",
                    color: store.accentColor,
                    title: store.isThai ? "ตกแต่งและกระจกใส" : "Appearance & Liquid Glass",
                    subtitle: store.isThai ? "ระดับความใสกระจก, สีหลัก, แสง Aurora" : "Glass level, accent color, Aurora glow"
                ) { currentPage = .appearance }
                Divider().padding(.leading, 54)
                settingsNavRow(
                    icon: "globe",
                    color: .green,
                    title: store.isThai ? "ภาษา วันที่ เวลา และตัวเลข" : "Language, Date & Numbers",
                    subtitle: store.isThai ? "ไทย/EN, พ.ศ./ค.ศ., 24 ชม., ซ่อนทศนิยม" : "TH/EN, Buddhist Era, 24h, decimals"
                ) { currentPage = .locale }
                Divider().padding(.leading, 54)
                settingsNavRow(
                    icon: "shield.lefthalf.filled",
                    color: .indigo,
                    title: store.isThai ? "ความเป็นส่วนตัว & สำรองข้อมูล" : "Privacy & Backup",
                    subtitle: store.isThai ? "ซ่อนยอดตอนเปิด, แจ้งเตือนบิล, Export/Import" : "Start hidden, bill reminders, JSON/CSV"
                ) { currentPage = .privacyBackup }
            }
            .kuraCardGlass(cornerRadius: 22)

            // Presets & Guide
            VStack(spacing: 0) {
                settingsNavRow(
                    icon: "bolt.fill",
                    color: .orange,
                    title: store.isThai ? "จัดการปุ่มลัดด่วน (Presets)" : "Manage Quick Presets",
                    subtitle: store.isThai ? "\(store.state.presets.count) ปุ่มลัด" : "\(store.state.presets.count) presets"
                ) { showPresetsSheet = true }
                Divider().padding(.leading, 54)
                settingsNavRow(
                    icon: "questionmark.circle.fill",
                    color: .teal,
                    title: store.isThai ? "คู่มือการใช้งาน" : "User Guide",
                    subtitle: store.isThai ? "วิธีใช้งานฟีเจอร์และคีย์ลัดต่างๆ" : "Tips, gestures & sync guide"
                ) { showGuideSheet = true }
            }
            .kuraCardGlass(cornerRadius: 22)

            // Version Card
            HStack(spacing: 12) {
                KuraToriiMark(size: 24, color: KuraPalette.toriiRed)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Kura Native iOS v0.6.1 (Build 10)")
                        .font(.subheadline.weight(.bold))
                    Text(store.isThai ? "Apple iOS 26 Liquid Glass · ฟังก์ชันครบตาม Kura Web v4" : "Apple iOS 26 Liquid Glass · Full Kura v4 Parity")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let newVer = store.availableAppUpdateVersion {
                        Text(store.isThai ? "มีอัปเดตใหม่ v\(newVer) พร้อมติดตั้งใน SideStore" : "Update v\(newVer) available in SideStore")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(KuraPalette.moonGold)
                    }
                }
                Spacer()
            }
            .padding(14)
            .kuraCardGlass(cornerRadius: 18)
        }
    }

    // MARK: - Sub-Page 1: Account & Sync

    private var accountSubPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "Google Apps Script Web App URL" : "GAS Web App URL")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                TextField("https://script.google.com/macros/s/...", text: $store.gasURL)
                    .font(.caption)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(10)
                    .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                Text(store.isThai ? "รหัส PIN (ถ้าตั้งไว้ใน Script)" : "PIN (if configured)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                SecureField("PIN", text: $store.gasPIN)
                    .padding(10)
                    .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                HStack(spacing: 10) {
                    Button {
                        Task { await store.pullFromGoogleSheet() }
                    } label: {
                        Label(store.isThai ? "ดึงจาก Sheet" : "Pull", systemImage: "icloud.and.arrow.down")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .kuraLiquidCapsule(tint: .blue, interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await store.pushToGoogleSheet() }
                    } label: {
                        Label(store.isThai ? "ส่งขึ้น Sheet" : "Push", systemImage: "icloud.and.arrow.up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .kuraLiquidCapsule(tint: store.accentColor, interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                if !store.lastSyncMessage.isEmpty {
                    Text(store.lastSyncMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)
        }
    }

    // MARK: - Sub-Page 2: Appearance & Liquid Glass

    private var appearanceSubPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Theme Mode
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "โหมดสี (Theme)" : "Color Scheme")
                    .font(.subheadline.weight(.bold))
                KuraSegmentedPill(
                    selection: $store.appearanceMode,
                    items: [
                        ("light", store.isThai ? "สว่าง" : "Light", "sun.max.fill"),
                        ("dark", store.isThai ? "มืด" : "Dark", "moon.fill"),
                        ("system", store.isThai ? "ตามเครื่อง" : "System", "iphone")
                    ]
                )
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)

            // Glass Opacity Level
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "ระดับความใสของ Liquid Glass" : "Liquid Glass Opacity")
                    .font(.subheadline.weight(.bold))
                KuraSegmentedPill(
                    selection: $store.glassOpacityLevel,
                    items: [
                        ("clear", store.isThai ? "ใสสุด 0%" : "Clear 0%", nil),
                        ("balanced", store.isThai ? "สมดุล 50%" : "Balanced 50%", nil),
                        ("solid", store.isThai ? "ทึบ 100%" : "Solid 100%", nil)
                    ]
                )
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)

            // Primary Accent Color Swatches
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "สีหลักของแอป (Accent Color)" : "Primary Accent Color")
                    .font(.subheadline.weight(.bold))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                    ForEach(KuraPalette.colorSwatches, id: \.self) { hex in
                        let selected = store.primaryAccentHex.uppercased() == hex.uppercased()
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.primaryAccentHex = hex
                            }
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: selected ? 3 : 0)
                                )
                                .shadow(color: Color(hex: hex).opacity(selected ? 0.55 : 0.15), radius: 5)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)

            // Aurora Glow Toggle
            Toggle(isOn: $store.auroraGlowEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.isThai ? "แสงบรรยากาศ Aurora ด้านหลัง" : "Aurora Ambient Glow")
                        .font(.subheadline.weight(.semibold))
                    Text(store.isThai ? "เพิ่มมิติแสงอุ่นให้ Liquid Glass สวยคมชัดยิ่งขึ้น" : "Adds warm ambient glow behind Liquid Glass cards")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 20)
        }
    }

    // MARK: - Sub-Page 3: Language, Date, Time & Numbers

    private var localeSubPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "ภาษา (Language)" : "Language")
                    .font(.subheadline.weight(.bold))
                HStack(spacing: 8) {
                    quickTogglePill(active: store.isThai, title: "ไทย") { store.setLanguage("th") }
                    quickTogglePill(active: !store.isThai, title: "English") { store.setLanguage("en") }
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)

            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "รูปแบบปี (Era)" : "Year Format")
                    .font(.subheadline.weight(.bold))
                HStack(spacing: 8) {
                    quickTogglePill(active: store.useBuddhistEra, title: store.isThai ? "พ.ศ." : "Buddhist Era") { store.useBuddhistEra = true }
                    quickTogglePill(active: !store.useBuddhistEra, title: store.isThai ? "ค.ศ." : "Gregorian") { store.useBuddhistEra = false }
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)

            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "รูปแบบเวลา (Time)" : "Time Format")
                    .font(.subheadline.weight(.bold))
                HStack(spacing: 8) {
                    quickTogglePill(active: store.use24HourTime, title: store.isThai ? "24 ชม." : "24-hour") { store.use24HourTime = true }
                    quickTogglePill(active: !store.use24HourTime, title: store.isThai ? "12 ชม. (AM/PM)" : "12-hour") { store.use24HourTime = false }
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)

            Toggle(isOn: Binding(
                get: { store.state.hideDecimals },
                set: { val in
                    store.state.hideDecimals = val
                    store.saveLocal()
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.isThai ? "ซ่อนทศนิยม (.00)" : "Hide Decimals (.00)")
                        .font(.subheadline.weight(.semibold))
                    Text(store.isThai ? "แสดงตัวเลขแบบจำนวนเต็มเพื่อความสะอาดตา" : "Display whole numbers without decimal places")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 20)
        }
    }

    // MARK: - Sub-Page 4: Privacy & Backup

    private var privacyBackupSubPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 12) {
                Toggle(isOn: $store.startHidden) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "ซ่อนยอดเงินอัตโนมัติตอนเปิดแอป" : "Hide Balances on Launch")
                            .font(.subheadline.weight(.semibold))
                        Text(store.isThai ? "ปิดตัวเลขเป็น •••••• ทุกครั้งที่เปิดแอป" : "Mask numbers automatically when opening Kura")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                Toggle(isOn: Binding(
                    get: { store.billNotificationsEnabled },
                    set: { enabled in
                        Task { await store.setBillNotifications(enabled: enabled) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "แจ้งเตือนบิลก่อนครบกำหนด" : "Bill Due Reminders")
                            .font(.subheadline.weight(.semibold))
                        Text(store.isThai ? "แจ้งเตือนในเครื่องล่วงหน้า 1 วัน เวลา 09:00 น." : "Local alert 1 day before due date at 09:00")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)

            // Export JSON, Export CSV, Import JSON
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "สำรองและนำเข้าข้อมูล" : "Backup & Import")
                    .font(.subheadline.weight(.bold))

                ShareLink(
                    item: store.exportJSONString(),
                    subject: Text("Kura Backup JSON")
                ) {
                    Label(store.isThai ? "ส่งออกไฟล์สำรอง (Export JSON)" : "Export JSON Backup", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .kuraLiquidCapsule(tint: store.accentColor.opacity(0.16), interactive: true)
                }
                .buttonStyle(.plain)

                ShareLink(
                    item: store.exportCSVString(),
                    subject: Text("Kura Transactions CSV")
                ) {
                    Label(store.isThai ? "ส่งออกตารางรายการ (Export CSV)" : "Export Transactions CSV", systemImage: "tablecells")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .kuraLiquidCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                Button {
                    importText = ""
                    importFeedback = ""
                    showImportJSONSheet = true
                } label: {
                    Label(store.isThai ? "นำเข้าข้อมูล (Import JSON)" : "Import JSON Backup", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .kuraLiquidCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                Button {
                    UIPasteboard.general.string = store.exportJSONString()
                    copiedFeedback = store.isThai ? "คัดลอก JSON ลงคลิปบอร์ดแล้ว" : "Copied JSON to clipboard"
                } label: {
                    Label(store.isThai ? "คัดลอก JSON ลงคลิปบอร์ด" : "Copy JSON to Clipboard", systemImage: "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)

                if !copiedFeedback.isEmpty {
                    Text(copiedFeedback)
                        .font(.caption2)
                        .foregroundStyle(.green)
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22)
        }
    }

    // MARK: - Helpers

    private func quickTogglePill(active: Bool, title: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { action() }
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(active ? .white : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .kuraLiquidCapsule(tint: active ? store.accentColor : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func settingsNavRow(icon: String, color: Color, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 32, height: 32)
                    .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
