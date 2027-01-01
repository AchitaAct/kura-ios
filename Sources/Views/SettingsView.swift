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
    @State private var isAuthenticating: Bool = false
    @State private var showSignOutConfirm: Bool = false
    @State private var pendingRestoreMeta: KuraLocalBackupMeta? = nil
    @State private var pendingDeleteBackupMeta: KuraLocalBackupMeta? = nil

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
                            subtitle: store.isThai ? "โหมดสี, 8 ฟอนต์ทดลอง (Apple + ไทย), สีหลัก" : "Theme, 8 test fonts, accent color"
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
                            Text("Kura Native iOS v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.8.6") (Build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "23"))")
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
            .scrollDismissesKeyboard(.interactively)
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
            store.isThai ? "ยืนยันลบไฟล์สำรองนี้?" : "Delete Backup Snapshot?",
            isPresented: Binding(get: { pendingDeleteBackupMeta != nil }, set: { if !$0 { pendingDeleteBackupMeta = nil } })
        ) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeleteBackupMeta = nil }
            Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                if let meta = pendingDeleteBackupMeta {
                    store.deleteLocalBackup(meta)
                }
                pendingDeleteBackupMeta = nil
            }
        } message: {
            if let meta = pendingDeleteBackupMeta {
                Text(meta.reason)
            }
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
        if store.accountProfile.isSignedIn {
            if store.hasCloudSync {
                return store.isThai ? "ซิงก์คลาวด์ + Google Sheet" : "Cloud Sync + Google Sheet"
            }
            if store.hasFirebaseCloudSync {
                return store.isThai ? "สำรองบนคลาวด์อัตโนมัติ" : "Automatic Cloud Backup"
            }
            return store.accountProfile.email
        }
        if store.hasCloudSync {
            if store.readOnlySheetSync {
                return store.isThai ? "Google Sheet · โหมดอ่านอย่างเดียว" : "Google Sheet · Safe Read-Only"
            }
            return store.isThai ? "เชื่อมต่อ Google Sheet แล้ว" : "Connected to Google Sheet"
        }
        return store.isThai ? "ยังไม่เข้าสู่ระบบ · เก็บในเครื่อง" : "Not signed in · Local only"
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

    // MARK: - Sub-Page 1: บัญชีและการเชื่อมต่อ (Consumer Account & Cloud Sync)

    private var accountInitials: String {
        let name = store.accountProfile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = name.first {
            return String(first).uppercased()
        }
        return "K"
    }

    private func triggerGoogleFirebaseSignIn() {
        let cid = KuraFirebaseService.shared.clientId
        isAuthenticating = true
        googleAuthStatus = store.isThai ? "กำลังเปิดหน้าเข้าสู่ระบบ Google..." : "Opening Google Sign-In..."
        KuraGoogleOAuthLauncher.shared.startSignIn(clientID: cid) { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let info):
                    googleAuthStatus = store.isThai ? "กำลังเชื่อมต่อบัญชี Kura Cloud..." : "Connecting to Kura Cloud..."
                    Task {
                        do {
                            let fbSession = try await KuraFirebaseService.shared.signInWithGoogle(
                                idToken: info.idToken,
                                accessToken: info.accessToken,
                                fallbackName: info.name,
                                fallbackEmail: info.email
                            )
                            await store.completeFirebaseSignIn(fbSession)
                            googleAuthStatus = ""
                        } catch {
                            googleAuthStatus = error.localizedDescription
                        }
                        isAuthenticating = false
                    }
                case .failure(let err):
                    isAuthenticating = false
                    let nsErr = err as NSError
                    if nsErr.domain == ASWebAuthenticationSessionErrorDomain && nsErr.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        googleAuthStatus = ""
                    } else {
                        googleAuthStatus = err.localizedDescription
                    }
                }
            }
        }
    }

    private var accountSubPage: some View {
        List {
            // Section 1: Consumer-Grade Profile / Sign-In Card
            Section {
                if store.accountProfile.isSignedIn {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [store.accentColor, store.accentColor.opacity(0.72)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 54, height: 54)
                                Text(accountInitials)
                                    .font(store.appFont(size: 22, weight: .bold))
                                    .foregroundStyle(Color.white)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(store.accountProfile.displayName)
                                    .font(store.appFont(size: 17, weight: .bold))
                                    .foregroundStyle(Color.primary)
                                Text(store.accountProfile.email)
                                    .font(store.appFont(size: 13, weight: .regular))
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)

                                HStack(spacing: 5) {
                                    if store.isCloudAccountSyncing {
                                        ProgressView()
                                            .scaleEffect(0.7)
                                    } else {
                                        Image(systemName: store.hasFirebaseCloudSync ? "checkmark.icloud.fill" : "icloud")
                                            .font(.caption2)
                                    }
                                    Text(store.isCloudAccountSyncing
                                         ? (store.isThai ? "กำลังซิงก์คลาวด์..." : "Syncing...")
                                         : (store.hasFirebaseCloudSync
                                            ? (store.isThai ? "สำรองบนคลาวด์อัตโนมัติ" : "Cloud Sync Active")
                                            : (store.isThai ? "บัญชีในเครื่อง" : "Local Profile")))
                                        .font(store.appFont(size: 11, weight: .semibold))
                                }
                                .foregroundStyle(store.hasFirebaseCloudSync ? Color.green : store.accentColor)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background((store.hasFirebaseCloudSync ? Color.green : store.accentColor).opacity(0.12), in: Capsule())
                                .padding(.top, 2)
                            }
                            Spacer(minLength: 0)
                        }

                        Text(store.hasCloudSync
                             ? (store.isThai ? "บัญชีนี้จดจำลิงก์ Google Sheet และสำรองข้อมูลอัตโนมัติเมื่อเปลี่ยนเครื่อง" : "Automatically saves your Sheet URL and cloud backups across devices.")
                             : (store.isThai ? "ข้อมูลกระเป๋า รายการ บิล และเป้าหมายของคุณจะถูกสำรองขึ้นคลาวด์อัตโนมัติ แม้ไม่ได้ใช้ Google Sheet" : "Your pockets, transactions, bills, and goals are automatically backed up to the cloud — no Google Sheet required."))
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 6)

                    if store.hasFirebaseCloudSync {
                        Button {
                            Task { await store.syncAccountToFirebaseCloud() }
                        } label: {
                            HStack {
                                Label(store.isThai ? "ซิงก์ข้อมูลขึ้นคลาวด์ตอนนี้" : "Sync to Cloud Now", systemImage: "arrow.triangle.2.circlepath.icloud")
                                    .font(store.appFont(size: 14, weight: .medium))
                                Spacer()
                                if store.isCloudAccountSyncing {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(store.isCloudAccountSyncing)
                    }

                    if !store.cloudAccountSyncStatus.isEmpty {
                        Text(store.cloudAccountSyncStatus)
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(Color.secondary)
                    }

                    Button(role: .destructive) {
                        showSignOutConfirm = true
                    } label: {
                        Label(store.isThai ? "ออกจากระบบ" : "Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                            .font(store.appFont(size: 14, weight: .medium))
                    }
                } else {
                    VStack(spacing: 14) {
                        VStack(spacing: 6) {
                            Image(systemName: "icloud.and.arrow.up.fill")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundStyle(store.accentColor)
                                .frame(width: 60, height: 60)
                                .background(store.accentColor.opacity(0.12), in: Circle())

                            Text(store.isThai ? "ซิงก์และสำรองข้อมูลอัตโนมัติ" : "Automatic Cloud Backup")
                                .font(store.appFont(size: 17, weight: .bold))
                                .foregroundStyle(Color.primary)

                            Text(store.isThai
                                 ? "เข้าสู่ระบบเพื่อเก็บข้อมูลข้ามเครื่องและกู้คืนอัตโนมัติ ใช้งานได้ทันทีแม้ไม่ได้ผูก Google Sheet"
                                 : "Sign in to back up and restore your data across devices — works seamlessly with or without Google Sheet.")
                                .font(store.appFont(size: 12.5, weight: .regular))
                                .foregroundStyle(Color.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)

                        VStack(spacing: 10) {
                            Button {
                                triggerGoogleFirebaseSignIn()
                            } label: {
                                HStack(spacing: 8) {
                                    if isAuthenticating {
                                        ProgressView()
                                            .tint(.white)
                                    } else {
                                        Image(systemName: "g.circle.fill")
                                            .font(.title3)
                                    }
                                    Text(store.isThai ? "ดำเนินการต่อด้วย Google" : "Continue with Google")
                                        .font(store.appFont(size: 15, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .foregroundStyle(Color.white)
                                .background(store.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(isAuthenticating)

                            Button {
                                signInProvider = "email"
                                showAccountSignInSheet = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "envelope.fill")
                                        .font(.subheadline)
                                    Text(store.isThai ? "เข้าสู่ระบบ / สมัครด้วยอีเมล" : "Sign In or Sign Up with Email")
                                        .font(store.appFont(size: 14, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .foregroundStyle(Color.primary)
                                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(isAuthenticating)
                        }

                        if !googleAuthStatus.isEmpty {
                            Text(googleAuthStatus)
                                .font(store.appFont(size: 12, weight: .regular))
                                .foregroundStyle(Color.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }

            // Section 2: Google Sheet (Optional / Power Users)
            Section {
                Toggle(isOn: $store.sheetSyncEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "เชื่อมต่อ Google Sheet" : "Connect Google Sheet")
                            .font(store.appFont(size: 14, weight: .medium))
                        Text(store.isThai ? "ไม่บังคับ — สำหรับผู้ที่ต้องการซิงก์กับสเปรดชีตเดิม" : "Optional — sync two-way with your personal spreadsheet")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(Color.secondary)
                    }
                }

                if store.sheetSyncEnabled {
                    Toggle(isOn: $store.readOnlySheetSync) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.isThai ? "โหมดอ่านอย่างเดียว (ปลอดภัย)" : "Safe Read-Only Mode")
                                .font(store.appFont(size: 14, weight: .medium))
                            Text(store.isThai
                                 ? "เปิดอยู่ = ดึงข้อมูลมาดูได้อย่างเดียว ไม่เขียนทับ Sheet จริง"
                                 : "ON = Pull only, prevents overwriting your live Sheet")
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(Color.secondary)
                        }
                    }

                    TextField("https://script.google.com/macros/s/...", text: $store.gasURL)
                        .font(store.appFont(size: 12, weight: .regular))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField(store.isThai ? "รหัสผ่านเสริม Apps Script (ถ้ามี)" : "Optional Script Passcode", text: $store.gasPIN)

                    Button {
                        Task {
                            await store.pullFromGoogleSheet()
                            if store.hasFirebaseCloudSync {
                                await store.syncAccountToFirebaseCloud()
                            }
                        }
                    } label: {
                        HStack {
                            Label(store.isThai ? "บันทึกและดึงข้อมูลจาก Sheet" : "Save & Pull from Sheet", systemImage: "icloud.and.arrow.down")
                            Spacer()
                            if store.isSyncing { ProgressView() }
                        }
                    }
                    .disabled(store.gasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncing)

                    Button {
                        Task {
                            await store.pushToGoogleSheet()
                            if store.hasFirebaseCloudSync {
                                await store.syncAccountToFirebaseCloud()
                            }
                        }
                    } label: {
                        Label(store.isThai ? "ส่งข้อมูลขึ้น Sheet" : "Push to Sheet", systemImage: "icloud.and.arrow.up")
                    }
                    .disabled(store.readOnlySheetSync || store.gasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncing)

                    if !store.lastSyncMessage.isEmpty {
                        Text(store.lastSyncMessage)
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(Color.secondary)
                    }
                }
            } header: {
                Text(store.isThai ? "Google Sheet (สำหรับผู้ใช้เดิม / ขั้นสูง)" : "Google Sheet (Advanced / Existing Users)")
            } footer: {
                if store.hasFirebaseCloudSync && store.sheetSyncEnabled {
                    Text(store.isThai
                         ? "ลิงก์ Google Sheet จะถูกบันทึกผูกไว้กับบัญชีของคุณโดยอัตโนมัติ"
                         : "Your Google Sheet URL is automatically saved to your signed-in account.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(KuraAmbientBackdrop())
        .navigationTitle(store.isThai ? "บัญชีและการเชื่อมต่อ" : "Account & Sync")
        .navigationBarTitleDisplayMode(.inline)
        .alert(store.isThai ? "ออกจากระบบ?" : "Sign Out?", isPresented: $showSignOutConfirm) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
            Button(store.isThai ? "ออกจากระบบ" : "Sign Out", role: .destructive) {
                store.signOutAccount()
            }
        } message: {
            Text(store.isThai
                 ? "ข้อมูลที่บันทึกไว้ในเครื่องจะยังคงอยู่ แต่จะหยุดซิงก์ขึ้นคลาวด์จนกว่าจะเข้าสู่ระบบใหม่"
                 : "Local data stays on this device, but cloud sync pauses until you sign in again.")
        }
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
                let fontOptions: [(id: String, name: String, desc: String, previewFont: Font)] = [
                    ("system", "Apple System (SF / สุขุมวิท)", store.isThai ? "ฟอนต์มาตรฐาน iOS แท้ คมชัด เนทีฟ" : "Native iOS System Sans", .system(size: 15, weight: .semibold, design: .default)),
                    ("rounded", "Apple Rounded (SF Rounded)", store.isThai ? "ฟอนต์ Apple หัวมน นุ่มตา" : "Native iOS Rounded Sans", .system(size: 15, weight: .semibold, design: .rounded)),
                    ("ibm_plex", "IBM Plex Sans Thai", store.isThai ? "คมชัด ทันสมัย สไตล์แอปการเงิน" : "Crisp modern banking Thai", .custom("IBMPlexSansThai-SemiBold", size: 15)),
                    ("prompt", "Prompt", store.isThai ? "เรขาคณิต โค้งมน อ่านสบายตา" : "Soft geometric Thai", .custom("Prompt-SemiBold", size: 15)),
                    ("kanit", "Kanit (คณิต)", store.isThai ? "ยอดนิยมในแอปไทย มีเอกลักษณ์ชัดเจน" : "Popular modern Thai sans", .custom("Kanit-SemiBold", size: 15)),
                    ("sarabun", "Sarabun (สารบรรณ)", store.isThai ? "เรียบร้อย คลาสสิก อ่านตัวเลขง่าย" : "Clean classic Thai", .custom("Sarabun-SemiBold", size: 15)),
                    ("anuphan", "Anuphan (อนุพันธ์)", store.isThai ? "มินิมอลร่วมสมัย สไตล์แอปยุคใหม่" : "Contemporary minimalist Thai", .custom("Anuphan-Regular", size: 15)),
                    ("noto_thai", "Noto Sans Thai", store.isThai ? "สะอาดตา มาตรฐาน Google / Android" : "Google standard Thai sans", .custom("NotoSansThai-Regular", size: 15))
                ]

                ForEach(fontOptions, id: \.id) { opt in
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            store.fontDesignStyle = opt.id
                        }
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(opt.name)
                                    .font(opt.previewFont)
                                    .foregroundStyle(Color.primary)
                                Text(opt.desc + " · 10,232.80")
                                    .font(opt.previewFont)
                                    .scaleEffect(0.82, anchor: .leading)
                                    .foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            if store.fontDesignStyle == opt.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(store.accentColor)
                            }
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text(store.isThai ? "ชุดฟอนต์ทดลอง (เลือกคัดได้ทั้งหมด 8 แบบ)" : "Font Showcase (8 Options)")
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
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingDeleteBackupMeta = meta
                            } label: {
                                Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                            }
                                                .tint(.red)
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
    @State private var isSignUp: Bool = false
    @State private var displayName: String = ""
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var authError: String = ""
    @State private var isSubmitting: Bool = false

    private var canSubmit: Bool {
        let em = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return em.contains("@") && password.count >= 6 && !isSubmitting
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(store.isThai ? "โหมด" : "Mode", selection: $isSignUp) {
                        Text(store.isThai ? "เข้าสู่ระบบ" : "Sign In").tag(false)
                        Text(store.isThai ? "สมัครสมาชิกใหม่" : "Create Account").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                }

                Section {
                    if isSignUp {
                        TextField(store.isThai ? "ชื่อที่แสดง (เช่น Act)" : "Display Name", text: $displayName)
                            .textContentType(.name)
                    }
                    TextField(store.isThai ? "อีเมล" : "Email", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField(store.isThai ? "รหัสผ่าน (อย่างน้อย 6 ตัวอักษร)" : "Password (6+ characters)", text: $password)
                        .textContentType(isSignUp ? .newPassword : .password)
                } footer: {
                    Text(store.isThai
                         ? "บัญชีนี้ใช้สำหรับสำรองข้อมูล Kura ขึ้นคลาวด์อัตโนมัติและกู้คืนข้ามเครื่อง"
                         : "Used to automatically back up and restore your Kura data across devices.")
                }

                if !authError.isEmpty {
                    Section {
                        Text(authError)
                            .font(store.appFont(size: 13, weight: .medium))
                            .foregroundStyle(Color.red)
                    }
                }

                Section {
                    Button {
                        submitEmailAuth()
                    } label: {
                        HStack {
                            Spacer()
                            if isSubmitting {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text(isSignUp
                                     ? (store.isThai ? "สร้างบัญชีและเริ่มซิงก์" : "Create Account")
                                     : (store.isThai ? "เข้าสู่ระบบ" : "Sign In"))
                                    .font(store.appFont(size: 15, weight: .semibold))
                            }
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        .foregroundStyle(Color.white)
                    }
                    .listRowBackground(canSubmit ? store.accentColor : Color.secondary.opacity(0.3))
                    .disabled(!canSubmit)
                }
            }
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationTitle(isSignUp
                             ? (store.isThai ? "สมัครสมาชิก Kura" : "Create Kura Account")
                             : (store.isThai ? "เข้าสู่ระบบด้วยอีเมล" : "Sign In with Email"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
            }
        }
    }

    private func submitEmailAuth() {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        authError = ""
        isSubmitting = true
        Task {
            do {
                let session = try await KuraFirebaseService.shared.signInWithEmail(
                    email: cleanEmail,
                    password: password,
                    isSignUp: isSignUp,
                    displayName: cleanName
                )
                await store.completeFirebaseSignIn(session)
                dismiss()
            } catch {
                authError = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}

final class KuraGoogleOAuthLauncher: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = KuraGoogleOAuthLauncher()
    private var activeSession: ASWebAuthenticationSession?

    struct OAuthResult {
        let name: String
        let email: String
        let idToken: String?
        let accessToken: String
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
            let idToken = json["id_token"] as? String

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
                    completion(.success(OAuthResult(name: name, email: email, idToken: idToken, accessToken: accessToken)))
                } else {
                    completion(.success(OAuthResult(name: "Google User", email: "google-account@gmail.com", idToken: idToken, accessToken: accessToken)))
                }
            }.resume()
        }.resume()
    }
}
