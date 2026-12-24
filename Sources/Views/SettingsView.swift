import SwiftUI
import UIKit
import AuthenticationServices
import CryptoKit

struct SettingsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var popToRootTrigger: Int = 0

    enum Route: Hashable {
        case account
        case appearance
        case locale
        case notifications
        case privacyBackup
    }

    @State private var navPath = NavigationPath()
    @State private var showPresetsSheet: Bool = false
    @State private var showGuideSheet: Bool = false
    @State private var showTagManager: Bool = false
    @State private var showImportJSONSheet: Bool = false
    @State private var showAccountSignInSheet: Bool = false
    @State private var signInProvider: String = "google"

    @State private var importText: String = ""
    @State private var importFeedback: String = ""
    @State private var copiedFeedback: String = ""
    @State private var googleAuthStatus: String = ""
    @State private var pendingRestoreMeta: KuraLocalBackupMeta? = nil

    var body: some View {
        NavigationStack(path: $navPath) {
            List {
                // Account & Sync Status Banner
                Section {
                    NavigationLink(value: Route.account) {
                        HStack(spacing: 12) {
                            Image(systemName: store.accountProfile.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle")
                                .font(.title2)
                                .foregroundStyle(store.accountProfile.isSignedIn ? store.accentColor : Color.secondary)
                                .frame(width: 38, height: 38)
                                .background(store.accentColor.opacity(0.12), in: Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.accountProfile.isSignedIn
                                     ? store.accountProfile.displayName
                                     : (store.isThai ? "บัญชีในเครื่อง (ยังไม่ได้เข้าสู่ระบบ)" : "Local Profile (Not Signed In)"))
                                    .font(store.appFont(size: 14, weight: .bold))
                                    .foregroundStyle(.primary)
                                Text(accountStatusSubtitle)
                                    .font(store.appFont(size: 11, weight: .regular))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }

                // Core Settings Menus (Clean Native NavigationStack + Left-Edge Swipe Back)
                Section {
                    NavigationLink(value: Route.account) {
                        settingsRowLabel(
                            icon: "person.badge.key.fill",
                            color: .blue,
                            title: store.isThai ? "บัญชีและการเชื่อมต่อ" : "Account & Sync",
                            subtitle: store.isThai ? "บัญชีผู้ใช้, Google Sheet, โหมดอ่านอย่างเดียว" : "Account, Google Sheet, Read-Only Mode"
                        )
                    }
                    NavigationLink(value: Route.appearance) {
                        settingsRowLabel(
                            icon: "paintpalette.fill",
                            color: store.accentColor,
                            title: store.isThai ? "การแสดงผลและธีม" : "Appearance & Theme",
                            subtitle: store.isThai ? "โหมดสี, IBM Plex Sans Thai / Prompt, สีหลัก" : "Theme, 2 sans fonts, accent color"
                        )
                    }
                    NavigationLink(value: Route.locale) {
                        settingsRowLabel(
                            icon: "globe",
                            color: .green,
                            title: store.isThai ? "ภาษา วันที่ และเวลา" : "Language, Date & Time",
                            subtitle: store.isThai ? "ไทย/EN, พ.ศ./ค.ศ., 24 ชม., ทศนิยม" : "TH/EN, Buddhist Era, 24h, decimals"
                        )
                    }
                    NavigationLink(value: Route.notifications) {
                        settingsRowLabel(
                            icon: "bell.badge.fill",
                            color: .red,
                            title: store.isThai ? "การแจ้งเตือน" : "Notifications",
                            subtitle: store.billNotificationsEnabled
                                ? (store.isThai ? "เปิดแจ้งเตือนบิลรายเดือนแล้ว" : "Bill reminders active")
                                : (store.isThai ? "ปิดอยู่" : "Off")
                        )
                    }
                    NavigationLink(value: Route.privacyBackup) {
                        settingsRowLabel(
                            icon: "shield.lefthalf.filled",
                            color: .indigo,
                            title: store.isThai ? "ความเป็นส่วนตัว & สำรองข้อมูล" : "Privacy & Backup",
                            subtitle: store.isThai ? "ประวัติสำรอง \(store.localBackups.count) ชุด, Export/Import" : "\(store.localBackups.count) snapshots, Export/Import"
                        )
                    }
                }

                // Tools & Guide
                Section {
                    Button {
                        showTagManager = true
                    } label: {
                        HStack {
                            settingsRowLabel(
                                icon: "tag.fill",
                                color: .pink,
                                title: store.isThai ? "จัดการ #แท็ก" : "Tag Manager",
                                subtitle: store.isThai ? "\(store.customTags.count) แท็กที่ตั้งค่าไว้" : "\(store.customTags.count) custom tags"
                            )
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(store.appFont(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        showPresetsSheet = true
                    } label: {
                        HStack {
                            settingsRowLabel(
                                icon: "bolt.fill",
                                color: .orange,
                                title: store.isThai ? "จัดการปุ่มลัดด่วน" : "Quick Presets",
                                subtitle: store.isThai ? "\(store.state.presets.count) ปุ่มลัด" : "\(store.state.presets.count) presets"
                            )
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(store.appFont(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        showGuideSheet = true
                    } label: {
                        HStack {
                            settingsRowLabel(
                                icon: "questionmark.circle.fill",
                                color: .teal,
                                title: store.isThai ? "คู่มือการใช้งาน" : "User Guide",
                                subtitle: store.isThai ? "วิธีใช้งานและเคล็ดลับต่างๆ" : "Tips & sync guide"
                            )
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(store.appFont(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                // Version Info Footer
                Section {
                    HStack(spacing: 12) {
                        KuraToriiMark(size: 22, color: KuraPalette.toriiRed)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Kura Native iOS v0.7.4 (Build 15)")
                                .font(store.appFont(size: 14, weight: .bold))
                            Text(store.isThai ? "Washi & Cedar Minimal · Apple iOS 26 Liquid Glass" : "Washi & Cedar Minimal · Apple iOS 26 Liquid Glass")
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(.secondary)
                            if let newVer = store.availableAppUpdateVersion {
                                Text(store.isThai ? "มีอัปเดตใหม่ v\(newVer) ใน SideStore" : "Update v\(newVer) available in SideStore")
                                    .font(store.appFont(size: 11, weight: .semibold))
                                    .foregroundStyle(store.accentColor)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationTitle(store.isThai ? "ตั้งค่า" : "Settings")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .account: accountSubPage
                case .appearance: appearanceSubPage
                case .locale: localeSubPage
                case .notifications: notificationsSubPage
                case .privacyBackup: privacyBackupSubPage
                }
            }
        }
        .onChange(of: popToRootTrigger) { _, _ in
            if !navPath.isEmpty {
                navPath = NavigationPath()
            }
        }
        .sheet(isPresented: $showPresetsSheet) {
            QuickPresetManagerSheet()
                .environmentObject(store)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showGuideSheet) {
            KuraGuideSheet()
                .environmentObject(store)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showTagManager) {
            TagManagerSheet()
                .environmentObject(store)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAccountSignInSheet) {
            AccountSignInSheet(provider: signInProvider)
                .environmentObject(store)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showImportJSONSheet) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    Text(store.isThai ? "วางข้อมูล JSON ที่สำรองไว้จาก Kura Web หรือ iOS ด้านล่าง:" : "Paste Kura JSON backup below:")
                        .font(store.appFont(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                    TextEditor(text: $importText)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    if !importFeedback.isEmpty {
                        Text(importFeedback)
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(store.accentColor)
                    }
                }
                .padding(16)
                .background(KuraAmbientBackdrop())
                .navigationTitle(store.isThai ? "นำเข้าข้อมูล (Import JSON)" : "Import JSON")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(store.isThai ? "ปิด" : "Close") { showImportJSONSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(store.isThai ? "นำเข้า" : "Import") {
                            store.createLocalBackupSnapshot(reason: store.isThai ? "ก่อนนำเข้า JSON" : "Pre-JSON Import")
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
            .presentationDetents([.large])
        }
        .alert(
            store.isThai ? "ยืนยันกู้คืนข้อมูลสำรอง?" : "Restore Backup Snapshot?",
            isPresented: Binding(get: { pendingRestoreMeta != nil }, set: { if !$0 { pendingRestoreMeta = nil } })
        ) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingRestoreMeta = nil }
            Button(store.isThai ? "กู้คืนตอนนี้" : "Restore Now", role: .destructive) {
                if let meta = pendingRestoreMeta {
                    _ = store.restoreLocalBackup(meta)
                }
                pendingRestoreMeta = nil
            }
        } message: {
            if let meta = pendingRestoreMeta {
                Text(store.isThai
                     ? "ข้อมูลปัจจุบันจะถูกสำรองเก็บไว้ก่อน และระบบจะกู้คืนจุดสำรอง \(meta.pocketsCount) กระเป๋า, \(meta.txsCount) รายการ"
                     : "Current state will be backed up first before restoring \(meta.pocketsCount) pockets, \(meta.txsCount) txs.")
            }
        }
    }

    private var accountStatusSubtitle: String {
        if store.hasCloudSync {
            if store.readOnlySheetSync {
                return store.isThai ? "Google Sheet · โหมดอ่านอย่างเดียว (ปลอดภัย)" : "Google Sheet · Safe Read-Only Mode"
            }
            return store.isThai ? "เชื่อมต่อ Google Sheet แล้ว" : "Connected to Google Sheet"
        }
        return store.isThai ? "โหมดใช้งานในเครื่อง (Offline)" : "Local Offline Mode"
    }

    private func settingsRowLabel(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(store.appFont(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(store.appFont(size: 14, weight: .medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(store.appFont(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Sub-Page 1: บัญชีและการเชื่อมต่อ (Account & Optional Google Sheet Sync)

    private var accountSubPage: some View {
        List {
            Section {
                if store.accountProfile.isSignedIn {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.largeTitle)
                            .foregroundStyle(store.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.accountProfile.displayName)
                                .font(store.appFont(size: 17, weight: .bold))
                            Text(store.accountProfile.email)
                                .font(store.appFont(size: 12, weight: .regular))
                                .foregroundStyle(.secondary)
                            Text(store.isThai ? "เชื่อมต่อแล้ว: \(store.accountProfile.linkedProviders.joined(separator: ", "))" : "Linked: \(store.accountProfile.linkedProviders.joined(separator: ", "))")
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(store.accentColor)
                        }
                    }
                    .padding(.vertical, 4)

                    Button {
                        signInProvider = store.accountProfile.linkedProviders.contains("google") ? "email" : "google"
                        showAccountSignInSheet = true
                    } label: {
                        Label(store.isThai ? "ผูกบัญชีเพิ่มเติม (Google / Email)" : "Link Another Account", systemImage: "link.badge.plus")
                    }

                    Button(role: .destructive) {
                        store.signOutAccount()
                    } label: {
                        Label(store.isThai ? "ออกจากระบบ" : "Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } else {
                    Button {
                        let cid = store.googleOAuthClientID.trimmingCharacters(in: .whitespacesAndNewlines)
                        let activeCID = cid.isEmpty ? "649348467159-244r67pl19ke4plt5c3afmvepd4j00fp.apps.googleusercontent.com" : cid
                        googleAuthStatus = store.isThai ? "กำลังเปิดหน้าเข้าสู่ระบบ Google..." : "Opening Google Sign-In..."
                        KuraGoogleOAuthLauncher.shared.startSignIn(clientID: activeCID) { result in
                            DispatchQueue.main.async {
                                switch result {
                                case .success(let info):
                                    googleAuthStatus = ""
                                    store.signInAccount(provider: "google", displayName: info.name, email: info.email)
                                case .failure(let err):
                                    let nsErr = err as NSError
                                    if nsErr.domain == ASWebAuthenticationSessionErrorDomain && nsErr.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                                        googleAuthStatus = ""
                                    } else {
                                        googleAuthStatus = err.localizedDescription
                                    }
                                }
                            }
                        }
                    } label: {
                        Label(store.isThai ? "เข้าสู่ระบบด้วย Google" : "Continue with Google", systemImage: "g.circle.fill")
                    }

                    if !googleAuthStatus.isEmpty {
                        Text(googleAuthStatus)
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(Color.secondary)
                    }

                    Button {
                        signInProvider = "email"
                        showAccountSignInSheet = true
                    } label: {
                        Label(store.isThai ? "เข้าสู่ระบบด้วยอีเมล" : "Continue with Email", systemImage: "envelope.fill")
                    }

                    HStack {
                        Label(store.isThai ? "Apple / iCloud Sync" : "Apple / iCloud Sync", systemImage: "apple.logo")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(store.isThai ? "เปิดก่อนขึ้น App Store" : "App Store Release")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(store.isThai ? "บัญชีผู้ใช้ Kura" : "Kura Account")
                DisclosureGroup(store.isThai ? "ตั้งค่า Google OAuth จริง (ไม่บังคับ)" : "Google OAuth Client ID (Optional)") {
                    TextField("xxxx.apps.googleusercontent.com", text: $store.googleOAuthClientID)
                        .font(store.appFont(size: 12, weight: .regular))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text(store.isThai
                         ? "ใส่ iOS OAuth Client ID จาก Google Cloud ของคุณเพื่อให้ปุ่ม Google เปิดหน้าล็อกอิน Google จริง"
                         : "Paste your Google Cloud iOS OAuth Client ID to open the real Google Sign-In browser sheet.")
                        .font(store.appFont(size: 11, weight: .regular))
                        .foregroundStyle(Color.secondary)
                }
            } footer: {
                Text(store.isThai
                     ? "จดจำข้อมูลและตั้งค่าของบัญชีบนเครื่อง และสามารถผูกหลายบัญชีพร้อมกันได้"
                     : "Remembers your profile and settings locally, with multi-account linking.")
            }

            Section {
                Toggle(isOn: $store.sheetSyncEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "เชื่อมต่อ Google Sheet (ทางเลือก)" : "Google Sheet Sync (Optional)")
                            .font(store.appFont(size: 14, weight: .medium))
                        Text(store.isThai ? "ปิดได้หากต้องการเก็บข้อมูลเฉพาะในเครื่อง" : "Turn off to keep data local-only")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                }

                if store.sheetSyncEnabled {
                    Toggle(isOn: $store.readOnlySheetSync) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.isThai ? "โหมดทดลอง (อ่านอย่างเดียว)" : "Safe Read-Only Mode")
                                .font(store.appFont(size: 14, weight: .medium))
                            Text(store.isThai
                                 ? "เปิดอยู่ = ดึงข้อมูลมาดูได้ แต่จะไม่เขียนทับ Google Sheet จริงจนกว่าจะปิด"
                                 : "ON = Pull only, blocks overwriting your live Google Sheet")
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(.secondary)
                        }
                    }

                    TextField("https://script.google.com/macros/s/...", text: $store.gasURL)
                        .font(store.appFont(size: 12, weight: .regular))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField(store.isThai ? "รหัส PIN (ถ้ามี)" : "PIN (optional)", text: $store.gasPIN)

                    Button {
                        Task { await store.pullFromGoogleSheet() }
                    } label: {
                        HStack {
                            Label(store.isThai ? "ดึงข้อมูลล่าสุดจาก Sheet" : "Pull Latest from Sheet", systemImage: "icloud.and.arrow.down")
                            Spacer()
                            if store.isSyncing { ProgressView() }
                        }
                    }
                    .disabled(store.gasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncing)

                    Button {
                        Task { await store.pushToGoogleSheet() }
                    } label: {
                        Label(store.isThai ? "ส่งข้อมูลขึ้น Sheet" : "Push to Sheet", systemImage: "icloud.and.arrow.up")
                    }
                    .disabled(store.readOnlySheetSync || store.gasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncing)

                    if !store.lastSyncMessage.isEmpty {
                        Text(store.lastSyncMessage)
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text(store.isThai ? "ซิงก์ Google Sheet" : "Google Sheet Sync")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(KuraAmbientBackdrop())
        .navigationTitle(store.isThai ? "บัญชีและการเชื่อมต่อ" : "Account & Sync")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sub-Page 2: การแสดงผลและธีม (Theme, 2 Sans Fonts, Accent Color — No Fake Glass Slider)

    private var appearanceSubPage: some View {
        List {
            Section(store.isThai ? "โหมดสี (Theme)" : "Color Scheme") {
                Picker(store.isThai ? "โหมดสี" : "Theme", selection: $store.appearanceMode) {
                    Text(store.isThai ? "สว่าง" : "Light").tag("light")
                    Text(store.isThai ? "มืด" : "Dark").tag("dark")
                    Text(store.isThai ? "ตามเครื่อง" : "System").tag("system")
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }

            Section {
                Picker(store.isThai ? "ฟอนต์ไทย" : "Thai Font", selection: $store.fontDesignStyle) {
                    Text("IBM Plex Sans Thai").tag("ibm_plex")
                    Text("Prompt").tag("prompt")
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))

                VStack(alignment: .leading, spacing: 6) {
                    Text(store.fontDesignStyle == "prompt"
                         ? (store.isThai ? "Prompt — โค้งมน นุ่มนวล อ่านสบาย" : "Prompt — Soft rounded geometric Thai")
                         : (store.isThai ? "IBM Plex Sans Thai — คลีน ทันสมัยแบบแอปธนาคาร" : "IBM Plex Sans Thai — Crisp modern banking"))
                        .font(store.appFont(size: 12, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                    Text("10,232.80")
                        .font(store.appFont(size: 28, weight: .bold))
                        .monospacedDigit()
                    Text(store.isThai ? "กระเป๋าเงิน · รายรับ · รายจ่าย · เป้าหมายออมเงิน" : "Pockets · Income · Expense · Savings Goal")
                        .font(store.appFont(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            } header: {
                Text(store.isThai ? "ฟอนต์ไทย (ฝังในแอป)" : "Bundled Thai Typography")
            }

            Section(store.isThai ? "สีหลักของแอป (Accent Color)" : "Primary Accent Color") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 14) {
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
                                .shadow(color: Color(hex: hex).opacity(selected ? 0.45 : 0.12), radius: 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(KuraAmbientBackdrop())
        .navigationTitle(store.isThai ? "การแสดงผลและธีม" : "Appearance & Theme")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sub-Page 3: ภาษา วันที่ และเวลา

    private var localeSubPage: some View {
        List {
            Section(store.isThai ? "ภาษา (Language)" : "Language") {
                Picker(store.isThai ? "ภาษา" : "Language", selection: Binding(
                    get: { store.isThai ? "th" : "en" },
                    set: { store.setLanguage($0) }
                )) {
                    Text("ไทย").tag("th")
                    Text("English").tag("en")
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }

            Section(store.isThai ? "รูปแบบปี (Era)" : "Year Format") {
                Picker(store.isThai ? "ปี" : "Era", selection: $store.useBuddhistEra) {
                    Text(store.isThai ? "พ.ศ." : "Buddhist Era").tag(true)
                    Text(store.isThai ? "ค.ศ." : "Gregorian").tag(false)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }

            Section(store.isThai ? "รูปแบบเวลา (Time)" : "Time Format") {
                Picker(store.isThai ? "เวลา" : "Time", selection: $store.use24HourTime) {
                    Text(store.isThai ? "24 ชม." : "24-hour").tag(true)
                    Text(store.isThai ? "12 ชม. (AM/PM)" : "12-hour").tag(false)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }

            Section(store.isThai ? "การแสดงตัวเลข" : "Numbers") {
                Toggle(isOn: Binding(
                    get: { store.state.hideDecimals },
                    set: { val in
                        store.state.hideDecimals = val
                        store.saveLocal()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "ซ่อนทศนิยม (.00)" : "Hide Decimals (.00)")
                            .font(store.appFont(size: 14, weight: .medium))
                        Text(store.isThai ? "แสดงตัวเลขแบบจำนวนเต็มเพื่อความสะอาดตา" : "Display whole numbers without decimals")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(KuraAmbientBackdrop())
        .navigationTitle(store.isThai ? "ภาษา วันที่ และเวลา" : "Language, Date & Time")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sub-Page 4: การแจ้งเตือน

    private var notificationsSubPage: some View {
        List {
            Section {
                Toggle(isOn: Binding(
                    get: { store.billNotificationsEnabled },
                    set: { enabled in
                        Task { await store.setBillNotifications(enabled: enabled) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "แจ้งเตือนบิลรายเดือนล่วงหน้า" : "Monthly Bill Reminders")
                            .font(store.appFont(size: 14, weight: .medium))
                        Text(store.isThai ? "แจ้งเตือนเวลา 09:00 น. ก่อนถึงวันครบกำหนดจ่ายบิล" : "Notify at 09:00 AM before bill due dates")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                }
            } footer: {
                let monthlyCount = store.state.bills.filter { !$0.isYearly }.count
                Text(store.isThai
                     ? "ปัจจุบันมีบิลรายเดือนที่ติดตามทั้งหมด \(monthlyCount) รายการ"
                     : "Currently tracking \(monthlyCount) monthly bills.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(KuraAmbientBackdrop())
        .navigationTitle(store.isThai ? "การแจ้งเตือน" : "Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sub-Page 5: ความเป็นส่วนตัว & สำรองข้อมูล (Local 10-Snapshot History + Export/Import)

    private var privacyBackupSubPage: some View {
        List {
            Section(store.isThai ? "ความเป็นส่วนตัว" : "Privacy") {
                Toggle(isOn: $store.startHidden) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "ซ่อนยอดเงินอัตโนมัติตอนเปิดแอป" : "Hide Balances on Launch")
                            .font(store.appFont(size: 14, weight: .medium))
                        Text(store.isThai ? "ปิดตัวเลขเป็น •••••• ทุกครั้งที่เปิดแอป" : "Mask numbers automatically when opening Kura")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button {
                    store.createLocalBackupSnapshot(reason: store.isThai ? "สำรองด้วยตนเอง" : "Manual Snapshot")
                    copiedFeedback = store.isThai ? "สร้างจุดสำรองข้อมูลในเครื่องแล้ว" : "Created local backup snapshot"
                } label: {
                    Label(store.isThai ? "สร้างจุดสำรองตอนนี้" : "Create Backup Snapshot Now", systemImage: "plus.circle.fill")
                }

                if store.localBackups.isEmpty {
                    Text(store.isThai ? "ยังไม่มีประวัติสำรองข้อมูล (ระบบจะสำรองให้อัตโนมัติทุกครั้งก่อนซิงก์)" : "No snapshots yet (created automatically before sync)")
                        .font(store.appFont(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.localBackups) { meta in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meta.reason)
                                    .font(store.appFont(size: 14, weight: .semibold))
                                Text("\(meta.timestamp.formatted(date: .abbreviated, time: .shortened)) · \(meta.pocketsCount) \(store.isThai ? "กระเป๋า" : "pockets"), \(meta.txsCount) \(store.isThai ? "รายการ" : "txs")")
                                    .font(store.appFont(size: 11, weight: .regular))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(store.isThai ? "กู้คืน" : "Restore") {
                                pendingRestoreMeta = meta
                            }
                            .font(store.appFont(size: 12, weight: .bold))
                            .foregroundStyle(store.accentColor)
                            .buttonStyle(.plain)
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            store.deleteLocalBackup(store.localBackups[idx])
                        }
                    }
                }
            } header: {
                Text(store.isThai ? "ประวัติสำรองข้อมูลในเครื่อง (เก็บสูงสุด 10 ชุด)" : "Local Backup Snapshots (Last 10)")
            }

            Section(store.isThai ? "ส่งออก / นำเข้าไฟล์" : "Export & Import") {
                Button {
                    UIPasteboard.general.string = store.exportJSONString()
                    copiedFeedback = store.isThai ? "คัดลอก JSON Backup ลงคลิปบอร์ดแล้ว" : "Copied JSON backup to clipboard"
                } label: {
                    Label(store.isThai ? "คัดลอก JSON Backup" : "Copy JSON Backup", systemImage: "doc.on.doc")
                }

                Button {
                    UIPasteboard.general.string = store.exportCSVString()
                    copiedFeedback = store.isThai ? "คัดลอก CSV รายการลงคลิปบอร์ดแล้ว" : "Copied CSV transactions to clipboard"
                } label: {
                    Label(store.isThai ? "คัดลอก CSV รายการธุรกรรม" : "Copy CSV Transactions", systemImage: "tablecells")
                }

                Button {
                    importText = ""
                    importFeedback = ""
                    showImportJSONSheet = true
                } label: {
                    Label(store.isThai ? "นำเข้าข้อมูลจาก JSON" : "Import from JSON", systemImage: "square.and.arrow.down")
                }

                if !copiedFeedback.isEmpty {
                    Text(copiedFeedback)
                        .font(store.appFont(size: 12, weight: .regular))
                        .foregroundStyle(.green)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(KuraAmbientBackdrop())
        .navigationTitle(store.isThai ? "ความเป็นส่วนตัว & สำรองข้อมูล" : "Privacy & Backup")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AccountSignInSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    let provider: String
    @State private var displayName: String = ""
    @State private var email: String = ""
    @State private var oauthStatus: String = ""

    var body: some View {
        NavigationStack {
            Form {
                if provider == "google" {
                    Section(store.isThai ? "Google OAuth (เปิดหน้าล็อกอิน Google จริง)" : "Real Google Sign-In (OAuth)") {
                        TextField("iOS Client ID (xxx.apps.googleusercontent.com)", text: $store.googleOAuthClientID)
                            .font(store.appFont(size: 12, weight: .regular))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Button {
                            let cid = store.googleOAuthClientID.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !cid.isEmpty else {
                                oauthStatus = store.isThai ? "กรุณาวาง Google iOS Client ID ก่อน หรือกรอกชื่อ-อีเมลด้านล่าง" : "Enter Google iOS Client ID first, or sign in below."
                                return
                            }
                            oauthStatus = store.isThai ? "กำลังเปิดหน้า Google..." : "Opening Google..."
                            KuraGoogleOAuthLauncher.shared.startSignIn(clientID: cid) { result in
                                DispatchQueue.main.async {
                                    switch result {
                                    case .success(let info):
                                        store.signInAccount(provider: "google", displayName: info.name, email: info.email)
                                        dismiss()
                                    case .failure(let err):
                                        oauthStatus = err.localizedDescription
                                    }
                                }
                            }
                        } label: {
                            Label(store.isThai ? "เปิดหน้าเข้าสู่ระบบ Google" : "Open Google Sign-In", systemImage: "safari.fill")
                                .font(store.appFont(size: 14, weight: .bold))
                                .foregroundStyle(store.accentColor)
                        }

                        if !oauthStatus.isEmpty {
                            Text(oauthStatus)
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }

                Section(provider == "google"
                        ? (store.isThai ? "หรือกรอกโปรไฟล์บัญชีในเครื่อง" : "Or Sign In Locally")
                        : (store.isThai ? "ข้อมูลบัญชีอีเมล" : "Email Account Info")) {
                    TextField(store.isThai ? "ชื่อที่แสดง (เช่น Act)" : "Display name", text: $displayName)
                    TextField(store.isThai ? "อีเมล (เช่น name@gmail.com)" : "Email address", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationTitle(provider == "google" ? "Google Account" : (store.isThai ? "เข้าสู่ระบบด้วยอีเมล" : "Email Sign In"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "เข้าสู่ระบบ" : "Sign In") {
                        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if store.accountProfile.isSignedIn {
                            store.linkAccountProvider(provider, displayName: cleanName, email: cleanEmail)
                        } else {
                            store.signInAccount(provider: provider, displayName: cleanName, email: cleanEmail)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                displayName = store.accountProfile.displayName
                email = store.accountProfile.email
            }
        }
    }
}

final class KuraGoogleOAuthLauncher: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = KuraGoogleOAuthLauncher()
    private var activeSession: ASWebAuthenticationSession?

    struct OAuthResult {
        let name: String
        let email: String
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let keyWindow = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) {
            return keyWindow
        }
        return scenes.first?.windows.first ?? ASPresentationAnchor()
    }

    private func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URLEncode(Data(bytes))
    }

    private func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URLEncode(Data(digest))
    }

    func startSignIn(clientID: String, completion: @escaping (Result<OAuthResult, Error>) -> Void) {
        let reversed = clientID.split(separator: ".").reversed().joined(separator: ".")
        let redirectURI = "\(reversed):/oauthredirect"
        let verifier = generateCodeVerifier()
        let challenge = codeChallenge(for: verifier)

        var comps = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account")
        ]
        guard let authURL = comps.url else {
            completion(.failure(NSError(domain: "KuraOAuth", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid Google OAuth Client ID"])))
            return
        }

        let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: reversed) { callbackURL, error in
            self.activeSession = nil
            if let error {
                completion(.failure(error))
                return
            }
            guard let callbackURL,
                  let cbComps = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                  let code = cbComps.queryItems?.first(where: { $0.name == "code" })?.value,
                  !code.isEmpty else {
                completion(.failure(NSError(domain: "KuraOAuth", code: -2, userInfo: [NSLocalizedDescriptionKey: "Missing authorization code from Google"])))
                return
            }

            // Exchange authorization code + PKCE verifier for access_token
            self.exchangeCodeForUserInfo(code: code, clientID: clientID, redirectURI: redirectURI, verifier: verifier, completion: completion)
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        self.activeSession = session
        session.start()
    }

    private func exchangeCodeForUserInfo(code: String, clientID: String, redirectURI: String, verifier: String, completion: @escaping (Result<OAuthResult, Error>) -> Void) {
        guard let tokenURL = URL(string: "https://oauth2.googleapis.com/token") else { return }
        var req = URLRequest(url: tokenURL)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var bodyComps = URLComponents()
        bodyComps.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "grant_type", value: "authorization_code")
        ]
        req.httpBody = bodyComps.percentEncodedQuery?.data(using: .utf8)

        URLSession.shared.dataTask(with: req) { data, _, err in
            if let err {
                completion(.failure(err))
                return
            }
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let accessToken = json["access_token"] as? String, !accessToken.isEmpty else {
                let errMsg = (data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })?["error_description"] as? String ?? "Failed to exchange Google token"
                completion(.failure(NSError(domain: "KuraOAuth", code: -3, userInfo: [NSLocalizedDescriptionKey: errMsg])))
                return
            }

            // Fetch real Google user profile (name + email)
            var infoReq = URLRequest(url: URL(string: "https://www.googleapis.com/oauth2/v3/userinfo")!)
            infoReq.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            URLSession.shared.dataTask(with: infoReq) { uData, _, uErr in
                if let uErr {
                    completion(.failure(uErr))
                    return
                }
                if let uData,
                   let uJson = try? JSONSerialization.jsonObject(with: uData) as? [String: Any] {
                    let email = (uJson["email"] as? String) ?? "google-user@gmail.com"
                    let name = (uJson["name"] as? String) ?? (email.components(separatedBy: "@").first ?? "Google User")
                    completion(.success(OAuthResult(name: name, email: email)))
                } else {
                    completion(.success(OAuthResult(name: "Google User", email: "google-account@gmail.com")))
                }
            }.resume()
        }.resume()
    }
}
