import Foundation
import SwiftUI
import UIKit

@MainActor
final class KuraStore: ObservableObject {
    @Published var state: KuraLocalState = KuraLocalState() {
        didSet {
            derivedCacheDirty = true
        }
    }

    private var derivedCacheDirty: Bool = true
    private var cachedSortedTxsStorage: [KuraTransaction] = []
    private var cachedPocketMapStorage: [String: KuraPocket] = [:]
    private let localPersistQueue = DispatchQueue(label: "com.kura.local.persist", qos: .utility)

    private func ensureDerivedCaches() {
        guard derivedCacheDirty else { return }
        derivedCacheDirty = false

        var pMap: [String: KuraPocket] = [:]
        pMap.reserveCapacity(state.pockets.count)
        for p in state.pockets {
            pMap[p.id] = p
        }
        cachedPocketMapStorage = pMap

        // Pre-parse transaction dates once per cache rebuild instead of O(N log N) parses during sorting
        let keyed: [(idx: Int, tx: KuraTransaction, parsedDate: Date?)] = state.txs.enumerated().map {
            ($0.offset, $0.element, KuraDateHelper.parsedDate(from: $0.element.date))
        }
        cachedSortedTxsStorage = keyed.sorted { a, b in
            if let d1 = a.parsedDate, let d2 = b.parsedDate, d1 != d2 {
                return d1 > d2
            } else if (a.parsedDate != nil) != (b.parsedDate != nil) {
                return a.parsedDate != nil
            }
            let ta = a.tx.time ?? ""
            let tb = b.tx.time ?? ""
            if ta != tb {
                return ta > tb
            }
            if let ra = a.tx.sheetRow, let rb = b.tx.sheetRow, ra != rb {
                return ra > rb
            }
            return a.idx < b.idx
        }.map { $0.tx }
    }
    @Published var gasURL: String {
        didSet { UserDefaults.standard.set(gasURL, forKey: "kura_gas_url") }
    }
    @Published var googleOAuthClientID: String {
        didSet { UserDefaults.standard.set(googleOAuthClientID, forKey: "kura_google_oauth_client_id") }
    }
    @Published var gasPIN: String {
        didSet { UserDefaults.standard.set(gasPIN, forKey: "kura_gas_pin") }
    }
    @Published var appearanceMode: String {
        didSet { UserDefaults.standard.set(appearanceMode, forKey: "kura_appearance") }
    }
    @Published var billNotificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(billNotificationsEnabled, forKey: "kura_bill_notifs") }
    }

    // MARK: - Kura v0.7.0 Clean Preferences, Account & Safe Sync
    /// "default" (Apple System Sans) | "rounded" (Rounded Warm Sans)
    /// "ibm_plex" (IBM Plex Sans Thai) | "prompt" (Prompt)
    @Published var fontDesignStyle: String {
        didSet { UserDefaults.standard.set(fontDesignStyle, forKey: "kura_font_design") }
    }
    @Published var customTags: [KuraCustomTag] = []
    @Published var hiddenTags: Set<String> = []
    /// "horizontal" | "stack" | "list"
    @Published var pocketViewStyle: String {
        didSet { UserDefaults.standard.set(pocketViewStyle, forKey: "kura_pocket_view") }
    }
    @Published var sheetSyncEnabled: Bool {
        didSet { UserDefaults.standard.set(sheetSyncEnabled, forKey: "kura_sheet_sync_enabled") }
    }
    /// Safe Test Mode: ON by default in v0.7.0 so testing never overwrites live Google Sheet until unlocked.
    @Published var readOnlySheetSync: Bool {
        didSet { UserDefaults.standard.set(readOnlySheetSync, forKey: "kura_readonly_sync_v07") }
    }
    @Published var accountProfile: KuraAccountProfile {
        didSet {
            if let data = try? JSONEncoder().encode(accountProfile) {
                UserDefaults.standard.set(data, forKey: "kura_account_profile")
            }
        }
    }
    @Published var firebaseSession: KuraFirebaseSession? {
        didSet {
            if let s = firebaseSession, let data = try? JSONEncoder().encode(s) {
                UserDefaults.standard.set(data, forKey: "kura_firebase_session")
            } else {
                UserDefaults.standard.removeObject(forKey: "kura_firebase_session")
            }
        }
    }
    @Published var cloudAccountSyncStatus: String = ""
    @Published var isCloudAccountSyncing: Bool = false
    private var firebaseSyncDebounceTask: Task<Void, Never>? = nil
    private var sheetPushDebounceTask: Task<Void, Never>? = nil
    @Published var localBackups: [KuraLocalBackupMeta] = []
    @Published var useBuddhistEra: Bool {
        didSet { UserDefaults.standard.set(useBuddhistEra, forKey: "kura_buddhist_era") }
    }
    @Published var use24HourTime: Bool {
        didSet { UserDefaults.standard.set(use24HourTime, forKey: "kura_24h_time") }
    }
    @Published var startHidden: Bool {
        didSet { UserDefaults.standard.set(startHidden, forKey: "kura_start_hidden") }
    }
    @Published var primaryAccentHex: String {
        didSet { UserDefaults.standard.set(primaryAccentHex, forKey: "kura_primary_accent") }
    }
    @Published var safeToSpendConfig: KuraSafeToSpendConfig {
        didSet {
            if let data = try? JSONEncoder().encode(safeToSpendConfig) {
                UserDefaults.standard.set(data, forKey: "kura_sts_config")
            }
        }
    }

    // MARK: - 5-Second Undo Toast State
    @Published var lastDeletedTx: KuraTransaction? = nil
    @Published var undoMessage: String = ""
    private var undoClearTask: Task<Void, Never>? = nil

    @Published var isSyncing: Bool = false
    @Published var lastSyncMessage: String = ""
    @Published var syncToastMessage: String = ""
    private var syncToastTask: Task<Void, Never>? = nil
    @Published var hasHydratedFromCloud: Bool = false
    private var hasPendingIntentionalDeletion: Bool = false
    @Published var availableAppUpdateVersion: String? = nil

    /// Lossless backup of the full remote JSON object so pushing never drops extra v3/v4 fields.
    private var rawCloudState: [String: Any] = [:]
    /// Persistent per-bill pocket preferences so GAS default "p1" fallback never overwrites user choices.
    private var billPocketOverrides: [String: String] = [:]

    private var localFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("kura_local_state.json")
    }

    init() {
        self.gasURL = UserDefaults.standard.string(forKey: "kura_gas_url") ?? ""
        self.gasPIN = UserDefaults.standard.string(forKey: "kura_gas_pin") ?? ""
        let savedClientID = UserDefaults.standard.string(forKey: "kura_google_oauth_client_id") ?? ""
        self.googleOAuthClientID = savedClientID.isEmpty ? "649348467159-244r67pl19ke4plt5c3afmvepd4j00fp.apps.googleusercontent.com" : savedClientID
        let savedURL = UserDefaults.standard.string(forKey: "kura_gas_url") ?? ""
        self.appearanceMode = UserDefaults.standard.string(forKey: "kura_appearance") ?? "system"
        self.billNotificationsEnabled = UserDefaults.standard.bool(forKey: "kura_bill_notifs")
        let savedFont = UserDefaults.standard.string(forKey: "kura_font_design") ?? "system"
        let validFonts = ["system", "rounded", "ibm_plex", "prompt", "kanit", "sarabun", "anuphan", "noto_thai"]
        self.fontDesignStyle = validFonts.contains(savedFont) ? savedFont : "system"
        if let tagData = UserDefaults.standard.data(forKey: "kura_custom_tags"),
           let decodedTags = try? JSONDecoder().decode([KuraCustomTag].self, from: tagData) {
            self.customTags = decodedTags
        }
        if let hiddenArr = UserDefaults.standard.stringArray(forKey: "kura_hidden_tags") {
            self.hiddenTags = Set(hiddenArr.map { $0.lowercased() })
        }
        self.pocketViewStyle = UserDefaults.standard.string(forKey: "kura_pocket_view") ?? "horizontal"
        self.sheetSyncEnabled = UserDefaults.standard.object(forKey: "kura_sheet_sync_enabled") as? Bool ?? !savedURL.isEmpty
        self.readOnlySheetSync = UserDefaults.standard.object(forKey: "kura_readonly_sync_v07") as? Bool ?? true
        if let accData = UserDefaults.standard.data(forKey: "kura_account_profile"),
           let decodedAcc = try? JSONDecoder().decode(KuraAccountProfile.self, from: accData) {
            self.accountProfile = decodedAcc
        } else {
            self.accountProfile = KuraAccountProfile()
        }
        if let fbData = UserDefaults.standard.data(forKey: "kura_firebase_session"),
           let decodedFB = try? JSONDecoder().decode(KuraFirebaseSession.self, from: fbData) {
            self.firebaseSession = decodedFB
        } else {
            self.firebaseSession = nil
        }
        self.useBuddhistEra = UserDefaults.standard.object(forKey: "kura_buddhist_era") as? Bool ?? true
        self.use24HourTime = UserDefaults.standard.object(forKey: "kura_24h_time") as? Bool ?? true
        self.startHidden = UserDefaults.standard.bool(forKey: "kura_start_hidden")
        self.primaryAccentHex = UserDefaults.standard.string(forKey: "kura_primary_accent") ?? "#EA580C"

        if let savedBillPockets = UserDefaults.standard.dictionary(forKey: "kura_bill_pocket_overrides") as? [String: String] {
            self.billPocketOverrides = savedBillPockets
        }
        if let stsData = UserDefaults.standard.data(forKey: "kura_sts_config"),
           let decodedSTS = try? JSONDecoder().decode(KuraSafeToSpendConfig.self, from: stsData) {
            self.safeToSpendConfig = decodedSTS
        } else {
            self.safeToSpendConfig = KuraSafeToSpendConfig()
        }

        loadLocal()
        loadBackupIndex()
        if self.startHidden {
            self.state.privacy = true
        }
    }

    var isThai: Bool { state.lang != "en" }

    var accentColor: Color {
        Color(hex: primaryAccentHex)
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var fontDesign: Font.Design {
        (fontDesignStyle == "rounded" || fontDesignStyle == "prompt") ? .rounded : .default
    }

    func appFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch fontDesignStyle {
        case "system":
            return .system(size: size, weight: weight, design: .default)
        case "rounded":
            return .system(size: size, weight: weight, design: .rounded)
        case "ibm_plex":
            switch weight {
            case .bold, .heavy, .black: return .custom("IBMPlexSansThai-Bold", size: size)
            case .semibold: return .custom("IBMPlexSansThai-SemiBold", size: size)
            case .medium: return .custom("IBMPlexSansThai-Medium", size: size)
            default: return .custom("IBMPlexSansThai-Regular", size: size)
            }
        case "prompt":
            switch weight {
            case .bold, .heavy, .black: return .custom("Prompt-Bold", size: size)
            case .semibold: return .custom("Prompt-SemiBold", size: size)
            case .medium: return .custom("Prompt-Medium", size: size)
            default: return .custom("Prompt-Regular", size: size)
            }
        case "kanit":
            switch weight {
            case .bold, .heavy, .black: return .custom("Kanit-Bold", size: size)
            case .semibold, .medium: return .custom("Kanit-SemiBold", size: size)
            default: return .custom("Kanit-Regular", size: size)
            }
        case "sarabun":
            switch weight {
            case .bold, .heavy, .black: return .custom("Sarabun-Bold", size: size)
            case .semibold, .medium: return .custom("Sarabun-SemiBold", size: size)
            default: return .custom("Sarabun-Regular", size: size)
            }
        case "anuphan":
            return .custom("Anuphan-Regular", size: size).weight(weight)
        case "noto_thai":
            return .custom("NotoSansThai-Regular", size: size).weight(weight)
        default:
            return .system(size: size, weight: weight, design: .default)
        }
    }

    func showSyncToast(_ message: String) {
        syncToastTask?.cancel()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            syncToastMessage = message
        }
        syncToastTask = Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.25)) {
                    self.syncToastMessage = ""
                }
            }
        }
    }

    func checkSideStoreUpdate() async {
        await checkForSideStoreUpdate()
    }

    func performBackgroundLaunchSync() async {
        async let updateTask: Void = checkSideStoreUpdate()
        if hasCloudSync {
            await pullFromGoogleSheet(timeout: 14)
        } else if hasFirebaseCloudSync, let session = firebaseSession {
            if let (refreshed, doc) = try? await fetchCloudDocWithRefresh(session) {
                self.firebaseSession = refreshed
                if let remoteJSON = doc?.kuraStateJSON, !remoteJSON.isEmpty,
                   let data = remoteJSON.data(using: .utf8),
                   let decodedState = try? JSONDecoder().decode(KuraLocalState.self, from: data),
                   self.state.txs.isEmpty {
                    self.state = decodedState
                    self.saveLocal()
                }
                showSyncToast(isThai ? "ซิงก์ข้อมูลคลาวด์สำเร็จ ✓" : "Cloud synced ✓")
            }
        }
        _ = await updateTask
    }

    private func saveCustomTags() {
        state.customTags = customTags
        if let data = try? JSONEncoder().encode(customTags) {
            UserDefaults.standard.set(data, forKey: "kura_custom_tags")
        }
        persistAndMaybePush()
    }

    private func saveHiddenTags() {
        UserDefaults.standard.set(Array(hiddenTags), forKey: "kura_hidden_tags")
    }

    func hideDerivedTag(_ rawTag: String) {
        let clean = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let normalized = (clean.hasPrefix("#") ? clean : "#" + clean).lowercased()
        hiddenTags.insert(normalized)
        saveHiddenTags()
        // Also remove if it existed in customTags
        let bare = String(normalized.dropFirst())
        if customTags.contains(where: { $0.name.lowercased() == bare }) {
            customTags.removeAll { $0.name.lowercased() == bare }
            hasPendingIntentionalDeletion = true
            saveCustomTags()
        }
    }

    func addCustomTag(name: String, colorHex: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard !cleaned.isEmpty else { return }
        let normalized = ("#" + cleaned).lowercased()
        if hiddenTags.remove(normalized) != nil {
            saveHiddenTags()
        }
        if !customTags.contains(where: { $0.name.lowercased() == cleaned.lowercased() }) {
            customTags.append(KuraCustomTag(id: "tag_" + UUID().uuidString.prefix(8), name: cleaned, colorHex: colorHex))
            saveCustomTags()
        }
    }

    func updateCustomTag(id: String, name: String, colorHex: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard !cleaned.isEmpty, let idx = customTags.firstIndex(where: { $0.id == id }) else { return }
        let normalized = ("#" + cleaned).lowercased()
        if hiddenTags.remove(normalized) != nil {
            saveHiddenTags()
        }
        customTags[idx].name = cleaned
        customTags[idx].colorHex = colorHex
        saveCustomTags()
    }

    func deleteCustomTag(id: String) {
        if let existing = customTags.first(where: { $0.id == id }) {
            hiddenTags.insert(existing.hashtag.lowercased())
            saveHiddenTags()
        }
        customTags.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        saveCustomTags()
    }

    func colorHex(forHashtag tag: String) -> String? {
        let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "").lowercased()
        return customTags.first(where: { $0.name.lowercased() == clean })?.colorHex
    }

    func cyclePocketViewStyle() {
        switch pocketViewStyle {
        case "horizontal": pocketViewStyle = "stack"
        case "stack": pocketViewStyle = "list"
        default: pocketViewStyle = "horizontal"
        }
    }

    // MARK: - Account Profile Actions

    func signInAccount(provider: String, displayName: String, email: String) {
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        var linked = accountProfile.linkedProviders
        if !linked.contains(provider) { linked.append(provider) }
        accountProfile = KuraAccountProfile(
            displayName: cleanName.isEmpty ? (cleanEmail.components(separatedBy: "@").first ?? "Kura User") : cleanName,
            email: cleanEmail,
            provider: provider,
            linkedProviders: linked,
            isSignedIn: true
        )
    }

    func linkAccountProvider(_ provider: String, displayName: String? = nil, email: String? = nil) {
        if !accountProfile.linkedProviders.contains(provider) {
            accountProfile.linkedProviders.append(provider)
        }
        if let dn = displayName?.trimmingCharacters(in: .whitespacesAndNewlines), !dn.isEmpty {
            accountProfile.displayName = dn
        }
        if let em = email?.trimmingCharacters(in: .whitespacesAndNewlines), !em.isEmpty {
            accountProfile.email = em
        }
        accountProfile.isSignedIn = true
    }

    var hasFirebaseCloudSync: Bool {
        firebaseSession != nil
    }

    func signOutAccount() {
        firebaseSyncDebounceTask?.cancel()
        firebaseSyncDebounceTask = nil
        firebaseSession = nil
        cloudAccountSyncStatus = ""
        accountProfile = KuraAccountProfile()
    }

    func completeFirebaseSignIn(_ session: KuraFirebaseSession) async {
        self.firebaseSession = session
        signInAccount(provider: session.provider, displayName: session.displayName, email: session.email)
        isCloudAccountSyncing = true
        cloudAccountSyncStatus = isThai ? "กำลังซิงก์ข้อมูลบัญชีจากคลาวด์..." : "Syncing account from cloud..."

        do {
            let (activeSession, cloudDoc) = try await fetchCloudDocWithRefresh(session)
            self.firebaseSession = activeSession

            if let doc = cloudDoc {
                var didRestoreSheetConfig = false
                if let remoteURL = doc.gasUrl, !remoteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let localURL = self.gasURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    if localURL.isEmpty {
                        self.gasURL = remoteURL
                        self.sheetSyncEnabled = doc.sheetSyncEnabled ?? true
                        didRestoreSheetConfig = true
                    }
                }
                if let remotePIN = doc.gasPin, !remotePIN.isEmpty {
                    if self.gasPIN.isEmpty {
                        self.gasPIN = remotePIN
                        didRestoreSheetConfig = true
                    }
                }

                if didRestoreSheetConfig && self.hasCloudSync {
                    cloudAccountSyncStatus = isThai ? "กู้คืนลิงก์ Sheet และ PIN จากบัญชีแล้ว" : "Restored Sheet URL & PIN from account"
                    await pullFromGoogleSheet()
                } else if let remoteJSON = doc.kuraStateJSON,
                          !remoteJSON.isEmpty,
                          let data = remoteJSON.data(using: .utf8),
                          let decodedState = try? JSONDecoder().decode(KuraLocalState.self, from: data),
                          !self.hasCloudSync,
                          self.state.txs.isEmpty {
                    self.state = decodedState
                    self.saveLocal()
                    cloudAccountSyncStatus = isThai ? "กู้คืนข้อมูลจากคลาวด์เรียบร้อยแล้ว" : "Restored data from Kura Cloud"
                } else {
                    await syncAccountToFirebaseCloud()
                }
            } else {
                await syncAccountToFirebaseCloud()
            }
        } catch {
            cloudAccountSyncStatus = isThai
                ? "เข้าสู่ระบบแล้ว (คลาวด์ยังไม่พร้อม: \(error.localizedDescription))"
                : "Signed in (cloud sync pending: \(error.localizedDescription))"
        }
        isCloudAccountSyncing = false
    }

    private func fetchCloudDocWithRefresh(_ session: KuraFirebaseSession) async throws -> (KuraFirebaseSession, KuraFirebaseCloudDoc?) {
        do {
            let doc = try await KuraFirebaseService.shared.fetchUserCloudDoc(uid: session.uid, idToken: session.idToken)
            return (session, doc)
        } catch {
            let refreshed = try await KuraFirebaseService.shared.refreshSession(session)
            let doc = try await KuraFirebaseService.shared.fetchUserCloudDoc(uid: refreshed.uid, idToken: refreshed.idToken)
            return (refreshed, doc)
        }
    }

    func syncAccountToFirebaseCloud() async {
        guard var session = firebaseSession else { return }
        isCloudAccountSyncing = true
        defer { isCloudAccountSyncing = false }

        var encodedJSON: String? = nil
        if let data = try? JSONEncoder().encode(state), data.count < 750_000 {
            encodedJSON = String(data: data, encoding: .utf8)
        }

        do {
            try await KuraFirebaseService.shared.saveUserCloudDoc(
                uid: session.uid,
                idToken: session.idToken,
                gasUrl: gasURL.trimmingCharacters(in: .whitespacesAndNewlines),
                gasPin: gasPIN,
                sheetSyncEnabled: sheetSyncEnabled,
                stateJSON: encodedJSON
            )
            let nowStr = KuraDateHelper.currentTimeHHmm()
            cloudAccountSyncStatus = isThai ? "ซิงก์ขึ้นคลาวด์แล้ว · \(nowStr)" : "Synced to Cloud · \(nowStr)"
        } catch {
            do {
                session = try await KuraFirebaseService.shared.refreshSession(session)
                self.firebaseSession = session
                try await KuraFirebaseService.shared.saveUserCloudDoc(
                    uid: session.uid,
                    idToken: session.idToken,
                    gasUrl: gasURL.trimmingCharacters(in: .whitespacesAndNewlines),
                    gasPin: gasPIN,
                    sheetSyncEnabled: sheetSyncEnabled,
                    stateJSON: encodedJSON
                )
                let nowStr = KuraDateHelper.currentTimeHHmm()
                cloudAccountSyncStatus = isThai ? "ซิงก์ขึ้นคลาวด์แล้ว · \(nowStr)" : "Synced to Cloud · \(nowStr)"
            } catch {
                cloudAccountSyncStatus = isThai
                    ? "ซิงก์คลาวด์ไม่สำเร็จ: \(error.localizedDescription)"
                    : "Cloud sync failed: \(error.localizedDescription)"
            }
        }
    }

    func scheduleFirebaseCloudSync() {
        guard firebaseSession != nil else { return }
        firebaseSyncDebounceTask?.cancel()
        firebaseSyncDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await syncAccountToFirebaseCloud()
        }
    }

    /// Extracts exact lowercase `#hashtag` tokens split on `#`, whitespace, and punctuation.
    static func extractHashtags(from text: String) -> Set<String> {
        var tags = Set<String>()
        var current: String? = nil
        let stopChars = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.;:!?()[]{}\"'"))
        for scalar in text.unicodeScalars {
            if scalar == "#" {
                if let c = current, c.count > 1 { tags.insert(c.lowercased()) }
                current = "#"
            } else if let c = current {
                if stopChars.contains(scalar) {
                    if c.count > 1 { tags.insert(c.lowercased()) }
                    current = nil
                } else {
                    current = c + String(scalar)
                }
            }
        }
        if let c = current, c.count > 1 { tags.insert(c.lowercased()) }
        return tags
    }

    var visiblePockets: [KuraPocket] {
        state.pockets.filter { !($0.hidden ?? false) }
    }

    /// Returns all visible pockets, plus `currentId` if editing an older record linked to a hidden pocket.
    func selectablePockets(including currentId: String? = nil) -> [KuraPocket] {
        var result = visiblePockets
        if let cid = currentId, !cid.isEmpty,
           !result.contains(where: { $0.id == cid }),
           let hiddenMatch = state.pockets.first(where: { $0.id == cid }) {
            result.append(hiddenMatch)
        }
        return result
    }

    var totalBalance: Double {
        visiblePockets.reduce(0) { $0 + $1.balance }
    }

    /// Computes estimated balance at the end of a historical month key by reversing later months' net flows.
    func historicalBalance(forMonthKey mk: String) -> Double {
        let cur = KuraDateHelper.currentMonthKey()
        if mk >= cur { return totalBalance }
        let visibleIds = Set(visiblePockets.map { $0.id })
        var bal = totalBalance
        for tx in state.txs {
            let txMonth = KuraDateHelper.monthKey(from: tx.date)
            guard txMonth > mk else { continue }
            if tx.type == "income" {
                if visibleIds.contains(tx.pocketId) { bal -= tx.amount }
            } else if tx.type == "expense" {
                if visibleIds.contains(tx.pocketId) { bal += tx.amount }
            } else if tx.type == "transfer" {
                if let toId = tx.toPocketId, !toId.isEmpty {
                    let fromVis = visibleIds.contains(tx.pocketId)
                    let toVis = visibleIds.contains(toId)
                    if fromVis && !toVis { bal += tx.amount }
                    else if !fromVis && toVis { bal -= tx.amount }
                } else if visibleIds.contains(tx.pocketId), let signed = tx.signedAmount {
                    bal -= signed
                }
            }
        }
        return bal
    }

    var unpaidMonthlyBills: [KuraBill] {
        let mk = KuraDateHelper.currentMonthKey()
        return state.bills.filter { !$0.isYearly && $0.lastPaidMonth != mk }
    }

    var unpaidMonthlyBillsCount: Int {
        unpaidMonthlyBills.count
    }

    var unpaidMonthlyBillsTotal: Double {
        unpaidMonthlyBills.reduce(0) { $0 + $1.amount }
    }

    /// Separate debt buckets so Owed, Installments, and Receivables are never conflated.
    var activeOwedDebts: [KuraDebt] {
        state.debts.filter { !$0.isSettled && $0.direction != "receivable" && !$0.isInstallment }
    }
    var activeInstallmentDebts: [KuraDebt] {
        state.debts.filter { !$0.isSettled && $0.isInstallment }
    }
    var activeReceivableDebts: [KuraDebt] {
        state.debts.filter { !$0.isSettled && $0.direction == "receivable" && !$0.isInstallment }
    }

    var debtsOwedTotal: Double {
        activeOwedDebts.reduce(0) { $0 + $1.remaining }
    }
    var debtsInstallmentTotal: Double {
        activeInstallmentDebts.reduce(0) { $0 + $1.remaining }
    }
    var debtsReceivableTotal: Double {
        activeReceivableDebts.reduce(0) { $0 + $1.remaining }
    }

    /// Net debt position: receivable minus direct owed (installments shown separately).
    var debtsNetSummary: Double {
        debtsReceivableTotal - debtsOwedTotal
    }

    var activeDebtsCount: Int {
        state.debts.filter { !$0.isSettled }.count
    }

    /// Clean #hashtag extractor: excludes pure numeric tags (#1, #2250112938), installment codes, and #สลิป.
    /// Tags extracted from past transaction notes that are not in customTags and not hidden.
    var derivedTransactionHashtags: [String] {
        let customSet = Set(customTags.map { $0.hashtag.lowercased() })
        let ignored: Set<String> = ["#สลิป", "#slip", "#ref", "#id"]
        var seen = Set<String>()
        var result: [String] = []
        for tx in sortedTxs {
            let combined = tx.title + " " + (tx.note ?? "")
            let words = combined.components(separatedBy: CharacterSet.whitespacesAndNewlines)
            for w in words where w.hasPrefix("#") && w.count > 1 {
                let tag = w.trimmingCharacters(in: CharacterSet(charactersIn: ",.;:()[]"))
                let body = String(tag.dropFirst())
                let lower = tag.lowercased()
                let isNumericOnly = !body.isEmpty && body.allSatisfy { $0.isNumber || $0 == "/" || $0 == "-" }
                if body.count >= 2 && !isNumericOnly && !ignored.contains(lower) && !hiddenTags.contains(lower) && !customSet.contains(lower) && !seen.contains(lower) {
                    seen.insert(lower)
                    result.append(tag)
                }
            }
        }
        return result
    }

    var allHashtags: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for ct in customTags {
            let h = ct.hashtag
            let lower = h.lowercased()
            if !h.isEmpty && !hiddenTags.contains(lower) && !seen.contains(lower) {
                seen.insert(lower)
                result.append(h)
            }
        }
        for tag in derivedTransactionHashtags {
            let lower = tag.lowercased()
            if !seen.contains(lower) {
                seen.insert(lower)
                result.append(tag)
            }
        }
        return Array(result.prefix(12))
    }

    // MARK: - Standalone Keyword Budgets CRUD & Calculation

    func budgetSpent(for budget: KuraBudget) -> Double {
        let cycle = (budget.cycle ?? "monthly").lowercased()
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // Monday start
        let now = Date()
        let todayISO = KuraDateHelper.isoString(from: now)
        let currentMonth = KuraDateHelper.currentMonthKey()
        let startOfWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let weekStartISO = KuraDateHelper.isoString(from: startOfWeek)
        let customDays = budget.cycleDays ?? 0
        let customStartISO: String = {
            let daysBack = max(1, customDays) - 1
            let startDate = cal.date(byAdding: .day, value: -daysBack, to: now) ?? now
            return KuraDateHelper.isoString(from: startDate)
        }()

        let keywords = (budget.keywords ?? []).map { $0.lowercased() }.filter { !$0.isEmpty }
        let nameKey = budget.name.lowercased()

        let matched = state.txs.filter { tx in
            guard tx.type == "expense" else { return false }
            if cycle == "custom" || (customDays > 0 && customDays != 7 && customDays != 30 && customDays != 31 && !cycle.contains("week") && !cycle.contains("month") && !cycle.contains("year")) {
                guard tx.date >= customStartISO && tx.date <= todayISO else { return false }
            } else if cycle.contains("week") || cycle.contains("สัปดาห์") {
                guard tx.date >= weekStartISO && tx.date <= todayISO else { return false }
            } else if cycle.contains("year") || cycle.contains("annual") || cycle.contains("ปี") {
                guard String(tx.date.prefix(4)) == String(currentMonth.prefix(4)) else { return false }
            } else {
                guard KuraDateHelper.monthKey(from: tx.date) == currentMonth else { return false }
            }
            if let pid = budget.pocketId, !pid.isEmpty, tx.pocketId == pid {
                return true
            }
            let hay = (tx.title + " " + (tx.note ?? "")).lowercased()
            if !keywords.isEmpty {
                return keywords.contains(where: { hay.contains($0) })
            }
            return hay.contains(nameKey)
        }
        let computed = matched.reduce(0) { $0 + $1.amount }
        let sheetSpent = max(0, budget.spent ?? 0)
        return max(computed, sheetSpent)
    }

    func addBudget(
        name: String,
        limit: Double,
        cycle: String = "monthly",
        cycleDays: Int? = nil,
        keywords: [String] = [],
        color: String = "#EA580C",
        displayMode: String = "spent",
        spent: Double? = 0,
        note: String? = nil,
        role: String = "budget",
        pocketId: String? = nil
    ) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, limit > 0 else { return }
        let resolvedDays: Int = {
            if let d = cycleDays, d > 0 { return d }
            let low = cycle.lowercased()
            if low.contains("week") || low.contains("สัปดาห์") { return 7 }
            if low.contains("year") || low.contains("annual") || low.contains("ปี") { return 365 }
            return 30
        }()
        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = KuraBudget(
            id: "sp_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            role: role,
            spent: max(0, spent ?? 0),
            limit: limit,
            color: color,
            pocketId: pocketId,
            cycle: cycle,
            cycleDays: resolvedDays,
            keywords: keywords.isEmpty ? nil : keywords,
            displayMode: displayMode,
            note: (cleanNote?.isEmpty == false) ? cleanNote : nil
        )
        state.budgets.append(b)
        persistAndMaybePush()
    }

    func updateBudget(
        id: String,
        name: String,
        limit: Double,
        cycle: String,
        cycleDays: Int? = nil,
        keywords: [String],
        color: String,
        displayMode: String,
        spent: Double? = nil,
        note: String? = nil
    ) {
        guard let idx = state.budgets.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, limit > 0 else { return }
        let resolvedDays: Int = {
            if let d = cycleDays, d > 0 { return d }
            let low = cycle.lowercased()
            if low.contains("week") || low.contains("สัปดาห์") { return 7 }
            if low.contains("year") || low.contains("annual") || low.contains("ปี") { return 365 }
            return 30
        }()
        state.budgets[idx].name = clean
        state.budgets[idx].limit = limit
        state.budgets[idx].cycle = cycle
        state.budgets[idx].cycleDays = resolvedDays
        state.budgets[idx].keywords = keywords.isEmpty ? nil : keywords
        state.budgets[idx].color = color
        state.budgets[idx].displayMode = displayMode
        if let s = spent {
            state.budgets[idx].spent = max(0, s)
        }
        if let n = note {
            let trimmed = n.trimmingCharacters(in: .whitespacesAndNewlines)
            state.budgets[idx].note = trimmed.isEmpty ? nil : trimmed
        }
        persistAndMaybePush()
    }

    func deleteBudget(id: String) {
        state.budgets.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    // MARK: - 5-Mode Safe-to-Spend Engine

    var daysRemainingInMonth: Int {
        KuraDateHelper.daysRemainingInMonth()
    }

    var safeToSpendDays: Int {
        switch safeToSpendConfig.mode {
        case "custom":
            return max(1, safeToSpendConfig.customDays)
        case "payday":
            return KuraDateHelper.daysUntilPayday(safeToSpendConfig.payday)
        case "eow":
            return KuraDateHelper.daysRemainingInWeek()
        case "weekly":
            return 7
        case "target_date":
            return KuraDateHelper.daysUntilTargetISO(safeToSpendConfig.targetDate)
        default: // "eom"
            return KuraDateHelper.daysRemainingInMonth()
        }
    }

    var safeToSpendPool: Double {
        let base: Double
        if !safeToSpendConfig.selectedPocketIds.isEmpty {
            let idSet = Set(safeToSpendConfig.selectedPocketIds)
            base = visiblePockets.filter { idSet.contains($0.id) }.reduce(0) { $0 + $1.balance }
        } else {
            let spendingPockets = visiblePockets.filter { ($0.goalTarget ?? 0) <= 0 && $0.role != "goal" }
            base = spendingPockets.isEmpty ? totalBalance : spendingPockets.reduce(0) { $0 + $1.balance }
        }
        let billDeduction = safeToSpendConfig.deductBills ? unpaidMonthlyBillsTotal : 0
        let reserve = max(0, safeToSpendConfig.reserveAmount)
        return max(0, base - billDeduction - reserve)
    }

    var safeToSpendDaily: Double {
        safeToSpendPool / Double(max(1, safeToSpendDays))
    }

    var safeToSpendWeekly: Double {
        min(safeToSpendPool, safeToSpendDaily * 7.0)
    }

    var safeToSpendDisplayAmount: Double {
        safeToSpendConfig.unit == "week" ? safeToSpendWeekly : safeToSpendDaily
    }

    var safeToSpendUnitLabel: String {
        if safeToSpendConfig.unit == "week" {
            return isThai ? "/ สัปดาห์" : "/ wk"
        }
        return isThai ? "/ วัน" : "/ day"
    }

    var safeToSpendModeLabel: String {
        switch safeToSpendConfig.mode {
        case "custom":
            return isThai ? "กำหนดเอง \(safeToSpendDays) วัน" : "Custom \(safeToSpendDays)d"
        case "payday":
            return isThai ? "ถึงวันเงินเดือนออก (\(safeToSpendDays) วัน)" : "To Payday (\(safeToSpendDays)d)"
        case "eow":
            return isThai ? "ถึงสิ้นสัปดาห์ (\(safeToSpendDays) วัน)" : "To Week End (\(safeToSpendDays)d)"
        case "weekly":
            return isThai ? "รายสัปดาห์ (คงที่ 7 วัน)" : "Weekly (Fixed 7d)"
        case "target_date":
            return isThai ? "ถึงวันที่กำหนด (\(safeToSpendDays) วัน)" : "To Target (\(safeToSpendDays)d)"
        default:
            return isThai ? "ถึงสิ้นเดือน (\(safeToSpendDays) วัน)" : "To Month End (\(safeToSpendDays)d)"
        }
    }

    /// Transactions sorted newest-first by parsed date, then time, then sheetRow/recency (no lexicographical tx-99 > tx-540 bug).
    var sortedTxs: [KuraTransaction] {
        ensureDerivedCaches()
        return cachedSortedTxsStorage
    }

    var hasCloudSync: Bool {
        sheetSyncEnabled && !gasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Local 10-Snapshot Backup History

    private var backupsDirURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("kura_backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var backupIndexURL: URL {
        backupsDirURL.appendingPathComponent("index.json")
    }

    private func loadBackupIndex() {
        guard let data = try? Data(contentsOf: backupIndexURL),
              let decoded = try? JSONDecoder().decode([KuraLocalBackupMeta].self, from: data) else {
            localBackups = []
            return
        }
        localBackups = decoded.sorted { $0.timestamp > $1.timestamp }
    }

    private func saveBackupIndex() {
        if let data = try? JSONEncoder().encode(localBackups) {
            try? data.write(to: backupIndexURL, options: .atomic)
        }
    }

    func createLocalBackupSnapshot(reason: String) {
        guard !state.pockets.isEmpty || !state.txs.isEmpty else { return }
        let id = "bk_" + String(Int(Date().timeIntervalSince1970 * 1000))
        let filename = "\(id).json"
        let fileURL = backupsDirURL.appendingPathComponent(filename)
        guard let data = try? JSONEncoder().encode(state) else { return }
        do {
            try data.write(to: fileURL, options: .atomic)
            let meta = KuraLocalBackupMeta(
                id: id,
                timestamp: Date(),
                filename: filename,
                pocketsCount: state.pockets.count,
                txsCount: state.txs.count,
                totalBalance: totalBalance,
                reason: reason
            )
            localBackups.insert(meta, at: 0)
            while localBackups.count > 10 {
                let removed = localBackups.removeLast()
                try? FileManager.default.removeItem(at: backupsDirURL.appendingPathComponent(removed.filename))
            }
            saveBackupIndex()
        } catch {}
    }

    func restoreLocalBackup(_ meta: KuraLocalBackupMeta) -> Bool {
        let fileURL = backupsDirURL.appendingPathComponent(meta.filename)
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(KuraLocalState.self, from: data) else {
            return false
        }
        createLocalBackupSnapshot(reason: isThai ? "ก่อนกู้คืนข้อมูล" : "Pre-restore")
        self.state = decoded
        if !decoded.customTags.isEmpty {
            self.customTags = decoded.customTags
            saveCustomTags()
        }
        saveLocal()
        refreshBillNotificationsIfEnabled()
        lastSyncMessage = isThai ? "กู้คืนข้อมูลสำรองสำเร็จแล้ว" : "Restored local backup"
        return true
    }

    func deleteLocalBackup(_ meta: KuraLocalBackupMeta) {
        try? FileManager.default.removeItem(at: backupsDirURL.appendingPathComponent(meta.filename))
        localBackups.removeAll { $0.id == meta.id }
        saveBackupIndex()
    }

    func pocketName(for id: String?) -> String {
        guard let id else { return "-" }
        return state.pockets.first(where: { $0.id == id })?.name ?? "-"
    }

    func pocket(for id: String?) -> KuraPocket? {
        guard let id else { return nil }
        ensureDerivedCaches()
        return cachedPocketMapStorage[id]
    }

    func loadLocal() {
        guard let data = try? Data(contentsOf: localFileURL),
              var decoded = try? JSONDecoder().decode(KuraLocalState.self, from: data) else {
            return
        }
        decoded.bills = normalizeBillPockets(decoded.bills)
        self.state = decoded
    }

    func saveLocal() {
        let snapshot = state
        let url = localFileURL
        localPersistQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private func persistAndMaybePush() {
        saveLocal()
        if hasCloudSync && hasHydratedFromCloud && !readOnlySheetSync {
            sheetPushDebounceTask?.cancel()
            sheetPushDebounceTask = Task {
                try? await Task.sleep(nanoseconds: 850_000_000)
                guard !Task.isCancelled else { return }
                await pushToGoogleSheet()
            }
        }
        scheduleFirebaseCloudSync()
    }

    func setBillNotifications(enabled: Bool) async {
        if enabled {
            let granted = await BillNotificationService.requestAndSchedule(bills: state.bills, isThai: isThai)
            billNotificationsEnabled = granted
        } else {
            billNotificationsEnabled = false
            BillNotificationService.cancelAll()
        }
    }

    private func refreshBillNotificationsIfEnabled() {
        guard billNotificationsEnabled else { return }
        let bills = state.bills
        let thai = isThai
        Task {
            await BillNotificationService.reschedule(bills: bills, isThai: thai)
        }
    }

    func togglePrivacy() {
        state.privacy.toggle()
        saveLocal()
    }

    func toggleLanguage() {
        state.lang = isThai ? "en" : "th"
        saveLocal()
        refreshBillNotificationsIfEnabled()
    }

    func setLanguage(_ code: String) {
        state.lang = (code == "en") ? "en" : "th"
        saveLocal()
        refreshBillNotificationsIfEnabled()
    }

    // MARK: - Backup Export / Import (JSON & CSV)

    func exportJSONString() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(state),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    func exportCSVString() -> String {
        var lines: [String] = ["Date,Time,Type,Title,Amount,Pocket,ToPocket,Note"]
        func csvEscape(_ s: String) -> String {
            let escaped = s.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        for tx in sortedTxs {
            let row = [
                csvEscape(tx.date),
                csvEscape(tx.time ?? ""),
                csvEscape(tx.type),
                csvEscape(tx.title),
                String(format: "%.2f", tx.amount),
                csvEscape(pocketName(for: tx.pocketId)),
                csvEscape(tx.toPocketId != nil ? pocketName(for: tx.toPocketId) : ""),
                csvEscape(tx.note ?? "")
            ].joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\n")
    }

    func importJSONString(_ raw: String) -> (ok: Bool, message: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8) else {
            return (false, isThai ? "ไม่พบข้อมูล JSON" : "Empty JSON input")
        }
        do {
            let decoded: KuraLocalState
            if let wrapper = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let nestedState = wrapper["state"] as? [String: Any] {
                let nestedData = try JSONSerialization.data(withJSONObject: nestedState)
                decoded = try JSONDecoder().decode(KuraLocalState.self, from: nestedData)
            } else {
                decoded = try JSONDecoder().decode(KuraLocalState.self, from: data)
            }
            createLocalBackupSnapshot(reason: isThai ? "ก่อนนำเข้า JSON" : "Pre-JSON Import")
            self.state = decoded
            if !decoded.customTags.isEmpty {
                self.customTags = decoded.customTags
                saveCustomTags()
            }
            refreshBillNotificationsIfEnabled()
            persistAndMaybePush()
            return (true, isThai ? "นำเข้าข้อมูลสำเร็จ (\(decoded.pockets.count) กระเป๋า, \(decoded.txs.count) รายการ)" : "Imported \(decoded.pockets.count) pockets, \(decoded.txs.count) txs")
        } catch {
            return (false, (isThai ? "รูปแบบ JSON ไม่ถูกต้อง: " : "Invalid JSON: ") + error.localizedDescription)
        }
    }

    // MARK: - Transactions & 5s Undo

    private func applyBalanceImpact(tx: KuraTransaction, multiplier: Double) {
        if let idx = state.pockets.firstIndex(where: { $0.id == tx.pocketId }) {
            switch tx.type {
            case "expense":
                state.pockets[idx].balance -= tx.amount * multiplier
            case "income":
                state.pockets[idx].balance += tx.amount * multiplier
            case "transfer":
                if let toId = tx.toPocketId, !toId.isEmpty {
                    state.pockets[idx].balance -= tx.amount * multiplier
                    if let toIdx = state.pockets.firstIndex(where: { $0.id == toId }) {
                        state.pockets[toIdx].balance += tx.amount * multiplier
                    }
                } else if let signed = tx.signedAmount {
                    state.pockets[idx].balance += signed * multiplier
                } else {
                    state.pockets[idx].balance -= tx.amount * multiplier
                }
            default:
                break
            }
        }
    }

    func logTransaction(title: String, amount: Double, type: KuraTxType, pocketId: String, toPocketId: String? = nil, date: Date = Date(), note: String? = nil) {
        guard amount > 0 else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let tx = KuraTransaction(
            id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)) + "_" + String(UUID().uuidString.prefix(6)),
            date: KuraDateHelper.isoString(from: date),
            title: cleanTitle.isEmpty ? type.label(isThai: isThai) : cleanTitle,
            amount: amount,
            type: type.rawValue,
            pocketId: pocketId,
            toPocketId: type == .transfer ? toPocketId : nil,
            note: (cleanNote?.isEmpty ?? true) ? nil : cleanNote,
            time: KuraDateHelper.currentTimeHHmm()
        )
        state.txs.insert(tx, at: 0)
        applyBalanceImpact(tx: tx, multiplier: 1.0)
        persistAndMaybePush()
    }

    func updateTransaction(id: String, title: String, amount: Double, type: KuraTxType, pocketId: String, toPocketId: String? = nil, date: Date, note: String? = nil) {
        guard amount > 0, let idx = state.txs.firstIndex(where: { $0.id == id }) else { return }
        let oldTx = state.txs[idx]
        applyBalanceImpact(tx: oldTx, multiplier: -1.0)

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let keptSigned: Double? = (type == .transfer && (toPocketId?.isEmpty ?? true) && oldTx.signedAmount != nil)
            ? ((oldTx.signedAmount ?? 0) >= 0 ? amount : -amount)
            : nil
        let updated = KuraTransaction(
            id: oldTx.id,
            date: KuraDateHelper.isoString(from: date),
            title: cleanTitle.isEmpty ? type.label(isThai: isThai) : cleanTitle,
            amount: amount,
            type: type.rawValue,
            pocketId: pocketId,
            toPocketId: type == .transfer ? toPocketId : nil,
            note: (cleanNote?.isEmpty ?? true) ? nil : cleanNote,
            time: oldTx.time,
            sheetRow: oldTx.sheetRow,
            sheetPocket: oldTx.pocketId == pocketId ? oldTx.sheetPocket : nil,
            signedAmount: keptSigned
        )
        state.txs[idx] = updated
        applyBalanceImpact(tx: updated, multiplier: 1.0)
        persistAndMaybePush()
    }

    func deleteTransaction(id: String) {
        guard let idx = state.txs.firstIndex(where: { $0.id == id }) else { return }
        let tx = state.txs.remove(at: idx)
        applyBalanceImpact(tx: tx, multiplier: -1.0)
        hasPendingIntentionalDeletion = true
        lastDeletedTx = tx
        undoMessage = isThai ? "ลบ \"\(tx.title)\" แล้ว" : "Deleted \"\(tx.title)\""
        undoClearTask?.cancel()
        undoClearTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                self.lastDeletedTx = nil
                self.undoMessage = ""
            }
        }
        persistAndMaybePush()
    }

    func undoDeleteTransaction() {
        guard let tx = lastDeletedTx else { return }
        undoClearTask?.cancel()
        lastDeletedTx = nil
        undoMessage = ""
        state.txs.insert(tx, at: 0)
        applyBalanceImpact(tx: tx, multiplier: 1.0)
        persistAndMaybePush()
    }

    // MARK: - Pockets

    func addPocket(name: String, balance: Double, color: String, icon: String = "wallet", role: String = "general", goalTarget: Double = 0, budgetLimit: Double = 0) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let p = KuraPocket(
            id: "p_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            balance: balance,
            color: color,
            icon: icon,
            role: role,
            hidden: false,
            goalTarget: goalTarget > 0 ? goalTarget : nil,
            budgetLimit: budgetLimit > 0 ? budgetLimit : nil
        )
        state.pockets.append(p)
        persistAndMaybePush()
    }

    func updatePocket(id: String, name: String, balance: Double? = nil, color: String, icon: String, role: String, goalTarget: Double, budgetLimit: Double, hidden: Bool? = nil) {
        guard let idx = state.pockets.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        state.pockets[idx].name = clean
        if let balance { state.pockets[idx].balance = balance }
        state.pockets[idx].color = color
        state.pockets[idx].icon = icon
        state.pockets[idx].role = role
        if let hidden { state.pockets[idx].hidden = hidden }
        state.pockets[idx].goalTarget = goalTarget > 0 ? goalTarget : nil
        state.pockets[idx].budgetLimit = budgetLimit > 0 ? budgetLimit : nil
        persistAndMaybePush()
    }

    func togglePocketHidden(id: String) {
        guard let idx = state.pockets.firstIndex(where: { $0.id == id }) else { return }
        let cur = state.pockets[idx].hidden ?? false
        state.pockets[idx].hidden = !cur
        persistAndMaybePush()
    }

    func deletePocket(id: String) {
        state.pockets.removeAll { $0.id == id }
        state.splitRules.removeAll { $0.pocketId == id }
        state.presets.removeAll { $0.pocketId == id }
        if safeToSpendConfig.selectedPocketIds.contains(id) {
            safeToSpendConfig.selectedPocketIds.removeAll { $0 == id }
        }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    // MARK: - Quick Presets

    func addPreset(label: String, amount: Double, pocketId: String, type: KuraTxType = .expense) {
        let clean = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let pr = KuraPreset(
            id: "pr_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            label: clean,
            amount: amount,
            pocketId: pocketId,
            type: type.rawValue
        )
        state.presets.append(pr)
        persistAndMaybePush()
    }

    func updatePreset(id: String, label: String, amount: Double, pocketId: String, type: KuraTxType) {
        guard let idx = state.presets.firstIndex(where: { $0.id == id }) else { return }
        let clean = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        state.presets[idx].label = clean
        state.presets[idx].amount = amount
        state.presets[idx].pocketId = pocketId
        state.presets[idx].type = type.rawValue
        persistAndMaybePush()
    }

    func deletePreset(id: String) {
        state.presets.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    // MARK: - Split Income Rules

    func addSplitRule(pocketId: String, mode: String, value: Double) {
        guard !pocketId.isEmpty, value > 0 else { return }
        let rule = KuraSplitRule(
            id: "sr_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            pocketId: pocketId,
            mode: mode,
            value: value
        )
        state.splitRules.append(rule)
        persistAndMaybePush()
    }

    func updateSplitRule(id: String, pocketId: String, mode: String, value: Double) {
        guard !pocketId.isEmpty, value > 0,
              let idx = state.splitRules.firstIndex(where: { $0.id == id }) else { return }
        state.splitRules[idx].pocketId = pocketId
        state.splitRules[idx].mode = mode
        state.splitRules[idx].value = value
        persistAndMaybePush()
    }

    func deleteSplitRule(id: String) {
        state.splitRules.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    func executeSplitIncome(totalAmount: Double, sourceTitle: String, date: Date = Date()) {
        guard totalAmount > 0, !state.splitRules.isEmpty else { return }
        let validPocketIds = Set(state.pockets.map { $0.id })
        let titleBase = sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = titleBase.isEmpty ? (isThai ? "แบ่งรายรับ" : "Split Income") : titleBase
        let nowTime = KuraDateHelper.currentTimeHHmm()
        var remaining = totalAmount

        for rule in state.splitRules where rule.mode == "fixed" && validPocketIds.contains(rule.pocketId) {
            let amt = min(remaining, max(0, rule.value))
            guard amt > 0 else { continue }
            remaining -= amt
            let tx = KuraTransaction(
                id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)) + "_" + String(UUID().uuidString.prefix(6)),
                date: KuraDateHelper.isoString(from: date),
                title: prefix,
                amount: amt,
                type: KuraTxType.income.rawValue,
                pocketId: rule.pocketId,
                note: "Split",
                time: nowTime
            )
            state.txs.insert(tx, at: 0)
            applyBalanceImpact(tx: tx, multiplier: 1.0)
        }

        for rule in state.splitRules where rule.mode != "fixed" && validPocketIds.contains(rule.pocketId) {
            let computed = (totalAmount * rule.value / 100.0)
            let amt = min(remaining, max(0, (computed * 100).rounded() / 100))
            guard amt > 0 else { continue }
            remaining -= amt
            let tx = KuraTransaction(
                id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)) + "_" + String(UUID().uuidString.prefix(6)),
                date: KuraDateHelper.isoString(from: date),
                title: prefix,
                amount: amt,
                type: KuraTxType.income.rawValue,
                pocketId: rule.pocketId,
                note: "Split (\(Int(rule.value))%)",
                time: nowTime
            )
            state.txs.insert(tx, at: 0)
            applyBalanceImpact(tx: tx, multiplier: 1.0)
        }
        persistAndMaybePush()
    }

    // MARK: - Bills

    private func saveBillPocketOverrides() {
        UserDefaults.standard.set(billPocketOverrides, forKey: "kura_bill_pocket_overrides")
    }

    private func recordBillPocketOverride(id: String, name: String, pocketId: String?) {
        let cleanPid = pocketId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        billPocketOverrides[id] = cleanPid
        let nameKey = "name:" + name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        billPocketOverrides[nameKey] = cleanPid
        saveBillPocketOverrides()
    }

    /// Prevents GAS's fallback `"p1"` (when the Bills tab has no Pocket column) from forcing every bill
    /// onto the first pocket ("เงินสำรองฉุกเฉิน"). Preserves user-chosen pockets across sync pulls,
    /// and automatically adopts genuine non-`p1` pocket IDs if a Pocket column is added to the Sheet later.
    private func normalizeBillPockets(_ bills: [KuraBill]) -> [KuraBill] {
        var overridesChanged = false
        let normalized: [KuraBill] = bills.map { bill in
            var copy = bill
            let rawPid = bill.pocketId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let nameKey = "name:" + bill.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let savedOverride = billPocketOverrides[bill.id] ?? billPocketOverrides[nameKey]

            if !rawPid.isEmpty && rawPid != "p1" {
                // Sheet/GAS supplied a real non-fallback pocket ID (2-way sync column support)
                copy.pocketId = rawPid
                if billPocketOverrides[bill.id] != rawPid {
                    billPocketOverrides[bill.id] = rawPid
                    billPocketOverrides[nameKey] = rawPid
                    overridesChanged = true
                }
            } else if let saved = savedOverride {
                // Restore user's explicit choice ("" = none, or specific pocket like เงินเก็บรายเดือน / p1)
                copy.pocketId = saved.isEmpty ? nil : saved
            } else if rawPid == "p1" {
                // Unset in Sheet (GAS fallback to first pocket) -> default to None instead of p1
                copy.pocketId = nil
            } else {
                copy.pocketId = nil
            }
            return copy
        }
        if overridesChanged {
            saveBillPocketOverrides()
        }
        return normalized
    }

    func addBill(name: String, amount: Double, dueDay: Int, dueText: String? = nil, cycle: String = "monthly", pocketId: String?, color: String = "#F59E0B", note: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let cleanPid = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : pocketId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let billId = "b_" + String(Int(Date().timeIntervalSince1970 * 1000))
        let bill = KuraBill(
            id: billId,
            name: clean,
            amount: amount,
            dueDay: min(31, max(1, dueDay)),
            dueText: (dueText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : dueText,
            cycle: cycle,
            pocketId: cleanPid,
            lastPaidMonth: nil,
            color: color,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        )
        state.bills.append(bill)
        recordBillPocketOverride(id: billId, name: clean, pocketId: cleanPid)
        refreshBillNotificationsIfEnabled()
        persistAndMaybePush()
    }

    func updateBill(id: String, name: String, amount: Double, dueDay: Int, dueText: String?, cycle: String, pocketId: String?, note: String?) {
        guard let idx = state.bills.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let cleanPid = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : pocketId?.trimmingCharacters(in: .whitespacesAndNewlines)
        state.bills[idx].name = clean
        state.bills[idx].amount = amount
        state.bills[idx].dueDay = min(31, max(1, dueDay))
        state.bills[idx].dueText = (dueText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : dueText
        state.bills[idx].cycle = cycle
        state.bills[idx].pocketId = cleanPid
        state.bills[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        recordBillPocketOverride(id: id, name: clean, pocketId: cleanPid)
        refreshBillNotificationsIfEnabled()
        persistAndMaybePush()
    }

    func markBillPaid(id: String, pocketId: String? = nil, deductFromPocket: Bool = true) {
        guard let idx = state.bills.firstIndex(where: { $0.id == id }) else { return }
        let bill = state.bills[idx]
        state.bills[idx].lastPaidMonth = KuraDateHelper.currentMonthKey()
        refreshBillNotificationsIfEnabled()
        let resolvedPid = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? pocketId : nil
        if deductFromPocket, let pid = resolvedPid, bill.amount > 0 {
            logTransaction(title: bill.name, amount: bill.amount, type: .expense, pocketId: pid, note: "Bill")
        } else {
            persistAndMaybePush()
        }
    }

    func unmarkBillPaid(id: String, revertPocket: Bool = true) {
        guard let idx = state.bills.firstIndex(where: { $0.id == id }) else { return }
        let bill = state.bills[idx]
        let curMonth = KuraDateHelper.currentMonthKey()
        state.bills[idx].lastPaidMonth = nil
        refreshBillNotificationsIfEnabled()
        if revertPocket,
           let matchedTx = sortedTxs.first(where: {
               $0.date.hasPrefix(curMonth) &&
               $0.title == bill.name &&
               abs($0.amount - bill.amount) < 0.01 &&
               ($0.note ?? "").lowercased().contains("bill")
           }) {
            deleteTransaction(id: matchedTx.id)
        } else {
            persistAndMaybePush()
        }
    }

    func resetBills(scope: String) {
        for idx in state.bills.indices {
            let bill = state.bills[idx]
            let matches: Bool
            switch scope {
            case "monthly":
                matches = !bill.isYearly && !bill.isOtherCycle
            case "yearly":
                matches = bill.isYearly
            case "other":
                matches = bill.isOtherCycle
            default:
                matches = true
            }
            if matches {
                state.bills[idx].lastPaidMonth = nil
            }
        }
        refreshBillNotificationsIfEnabled()
        persistAndMaybePush()
    }

    func resetMonthlyBills() {
        resetBills(scope: "monthly")
    }

    func deleteBill(id: String) {
        if let existing = state.bills.first(where: { $0.id == id }) {
            let nameKey = "name:" + existing.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            billPocketOverrides.removeValue(forKey: id)
            billPocketOverrides.removeValue(forKey: nameKey)
            saveBillPocketOverrides()
        }
        state.bills.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        refreshBillNotificationsIfEnabled()
        persistAndMaybePush()
    }

    // MARK: - Shopping & Purchase History

    func addShoppingItem(name: String, amount: Double, pocketId: String?, note: String? = nil, category: String? = nil, phase: String? = nil, priority: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let item = KuraShoppingItem(
            id: "s_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: max(0, amount),
            pocketId: pocketId,
            bought: false,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note,
            category: (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category,
            phase: (phase?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : phase,
            priority: (priority?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : priority
        )
        state.shopping.insert(item, at: 0)
        persistAndMaybePush()
    }

    func updateShoppingItem(id: String, name: String, amount: Double, pocketId: String?, note: String?, category: String?, phase: String? = nil, priority: String? = nil) {
        guard let idx = state.shopping.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        state.shopping[idx].name = clean
        state.shopping[idx].amount = max(0, amount)
        state.shopping[idx].pocketId = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : pocketId
        state.shopping[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        state.shopping[idx].category = (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category
        state.shopping[idx].phase = (phase?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : phase
        if let priority {
            state.shopping[idx].priority = priority.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : priority
        }
        persistAndMaybePush()
    }

    func completeShoppingItem(id: String, addToHistory: Bool, deductFromPocket: Bool, pocketId: String?) {
        guard let idx = state.shopping.firstIndex(where: { $0.id == id }) else { return }
        state.shopping[idx].bought = true
        let item = state.shopping[idx]
        if addToHistory {
            let hist = KuraPurchaseHistory(
                id: "ph_" + String(Int(Date().timeIntervalSince1970 * 1000)),
                date: KuraDateHelper.todayISO(),
                name: item.name,
                price: item.amount,
                sellPrice: nil,
                category: item.category,
                note: item.note,
                paymentStatus: isThai ? "จ่ายแล้ว" : "Paid",
                deliveryStatus: isThai ? "ได้รับแล้ว" : "Delivered"
            )
            state.purchaseHistory.insert(hist, at: 0)
        }
        let resolvedPid = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? pocketId : nil
        if deductFromPocket && item.amount > 0, let pid = resolvedPid {
            logTransaction(title: item.name, amount: item.amount, type: .expense, pocketId: pid, note: "Shopping")
            return
        }
        persistAndMaybePush()
    }

    func toggleShoppingBought(id: String, recordTransaction: Bool = false) {
        guard let idx = state.shopping.firstIndex(where: { $0.id == id }) else { return }
        if !state.shopping[idx].bought {
            completeShoppingItem(id: id, addToHistory: recordTransaction, deductFromPocket: recordTransaction, pocketId: state.shopping[idx].pocketId)
        } else {
            state.shopping[idx].bought = false
            persistAndMaybePush()
        }
    }

    func deleteShoppingItem(id: String) {
        state.shopping.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    func addPurchaseHistory(name: String, price: Double, sellPrice: Double? = nil, date: Date? = Date(), category: String? = nil, note: String? = nil, paymentStatus: String? = nil, deliveryStatus: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, price >= 0 else { return }
        let cleanSell = (sellPrice ?? 0) > 0 ? sellPrice : nil
        let dateStr = date.map { KuraDateHelper.isoString(from: $0) } ?? ""
        let item = KuraPurchaseHistory(
            id: "ph_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            date: dateStr,
            name: clean,
            price: price,
            sellPrice: cleanSell,
            category: (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note,
            paymentStatus: (paymentStatus?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : paymentStatus,
            deliveryStatus: (deliveryStatus?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : deliveryStatus
        )
        state.purchaseHistory.insert(item, at: 0)
        persistAndMaybePush()
    }

    func updatePurchaseHistory(id: String, name: String, price: Double, sellPrice: Double? = nil, date: Date?, category: String?, note: String?, paymentStatus: String? = nil, deliveryStatus: String? = nil) {
        guard let idx = state.purchaseHistory.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        state.purchaseHistory[idx].name = clean
        state.purchaseHistory[idx].price = max(0, price)
        state.purchaseHistory[idx].sellPrice = (sellPrice ?? 0) > 0 ? sellPrice : nil
        state.purchaseHistory[idx].date = date.map { KuraDateHelper.isoString(from: $0) } ?? ""
        state.purchaseHistory[idx].category = (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category
        state.purchaseHistory[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        state.purchaseHistory[idx].paymentStatus = (paymentStatus?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : paymentStatus
        state.purchaseHistory[idx].deliveryStatus = (deliveryStatus?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : deliveryStatus
        persistAndMaybePush()
    }

    func deletePurchaseHistory(id: String) {
        state.purchaseHistory.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    // MARK: - Portfolio DCA

    func addPortfolioItem(symbol: String, name: String, date: Date, cost: Double, currentValue: Double?, note: String?) {
        let cleanSym = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanSym.isEmpty, cost > 0 else { return }
        let item = KuraPortfolioItem(
            id: "pf_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            symbol: cleanSym,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? cleanSym : name.trimmingCharacters(in: .whitespacesAndNewlines),
            date: KuraDateHelper.isoString(from: date),
            cost: cost,
            currentValue: currentValue ?? cost,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        )
        state.portfolio.insert(item, at: 0)
        persistAndMaybePush()
    }

    func updatePortfolioItem(id: String, symbol: String, name: String, date: Date, cost: Double, currentValue: Double?, note: String?) {
        guard let idx = state.portfolio.firstIndex(where: { $0.id == id }) else { return }
        let cleanSym = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanSym.isEmpty, cost > 0 else { return }
        state.portfolio[idx].symbol = cleanSym
        state.portfolio[idx].name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? cleanSym : name.trimmingCharacters(in: .whitespacesAndNewlines)
        state.portfolio[idx].date = KuraDateHelper.isoString(from: date)
        state.portfolio[idx].cost = cost
        state.portfolio[idx].currentValue = currentValue ?? cost
        state.portfolio[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        persistAndMaybePush()
    }

    func deletePortfolioItem(id: String) {
        state.portfolio.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    // MARK: - Debts

    func addDebt(name: String, amount: Double, direction: String, pocketId: String?, note: String? = nil, rawType: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let resolvedType = rawType ?? (direction == "receivable" ? "receivable" : "owe")
        let debt = KuraDebt(
            id: "d_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: amount,
            paid: 0,
            direction: direction,
            rawType: resolvedType,
            pocketId: pocketId,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        )
        state.debts.append(debt)
        persistAndMaybePush()
    }

    func updateDebt(id: String, name: String, amount: Double, direction: String, pocketId: String?, note: String?, rawType: String? = nil) {
        guard let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        state.debts[idx].name = clean
        state.debts[idx].amount = amount
        if state.debts[idx].paid > amount { state.debts[idx].paid = amount }
        state.debts[idx].direction = direction
        if let rawType {
            state.debts[idx].rawType = rawType
        } else {
            state.debts[idx].rawType = direction == "receivable" ? "receivable" : "owe"
        }
        state.debts[idx].pocketId = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : pocketId
        state.debts[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        persistAndMaybePush()
    }

    func recordDebtPayment(id: String, paymentAmount: Double, pocketId: String?, affectPocket: Bool = true) {
        guard paymentAmount > 0, let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        let debt = state.debts[idx]
        let applied = min(debt.remaining, paymentAmount)
        guard applied > 0 else { return }
        state.debts[idx].paid += applied
        let resolvedPid = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? pocketId : nil
        let shouldAffect = affectPocket && resolvedPid != nil
        var hist = state.debts[idx].history ?? []
        hist.insert(KuraDebtPayment(
            date: KuraDateHelper.todayISO(),
            amount: applied,
            kind: "pay",
            pocketId: shouldAffect ? resolvedPid : nil,
            note: nil
        ), at: 0)
        state.debts[idx].history = hist
        if shouldAffect, let pid = resolvedPid {
            let txType: KuraTxType = (debt.direction == "receivable") ? .income : .expense
            let prefix = (debt.direction == "receivable") ? (isThai ? "รับคืน: " : "Received: ") : (isThai ? "คืนหนี้: " : "Repay: ")
            logTransaction(title: prefix + debt.name, amount: applied, type: txType, pocketId: pid, note: "Debt")
        } else {
            persistAndMaybePush()
        }
    }

    func addDebtAmount(id: String, addedAmount: Double, affectPocket: Bool = false, pocketId: String? = nil) {
        guard addedAmount > 0, let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        let debt = state.debts[idx]
        state.debts[idx].amount += addedAmount
        let resolvedPid = (pocketId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? pocketId : nil
        let shouldAffect = affectPocket && resolvedPid != nil
        var hist = state.debts[idx].history ?? []
        hist.insert(KuraDebtPayment(
            date: KuraDateHelper.todayISO(),
            amount: addedAmount,
            kind: "add",
            pocketId: shouldAffect ? resolvedPid : nil,
            note: nil
        ), at: 0)
        state.debts[idx].history = hist
        if shouldAffect, let pid = resolvedPid {
            let txType: KuraTxType = (debt.direction == "receivable") ? .expense : .income
            let prefix = (debt.direction == "receivable") ? (isThai ? "ให้ยืมเพิ่ม: " : "Lent more: ") : (isThai ? "กู้เพิ่ม: " : "Borrowed more: ")
            logTransaction(title: prefix + debt.name, amount: addedAmount, type: txType, pocketId: pid, note: "Debt")
        } else {
            persistAndMaybePush()
        }
    }

    func deleteDebtPaymentEntry(debtId: String, entry: KuraDebtPayment, revertPocket: Bool = true) {
        guard let idx = state.debts.firstIndex(where: { $0.id == debtId }) else { return }
        let debt = state.debts[idx]
        let isAdd = (entry.kind == "add")
        var didRemoveFromHistory = false
        if var hist = state.debts[idx].history, let hIdx = hist.firstIndex(where: { $0.id == entry.id }) {
            hist.remove(at: hIdx)
            state.debts[idx].history = hist
            didRemoveFromHistory = true
        }
        if isAdd {
            state.debts[idx].amount = max(0, state.debts[idx].amount - entry.amount)
            if state.debts[idx].paid > state.debts[idx].amount {
                state.debts[idx].paid = state.debts[idx].amount
            }
        } else {
            state.debts[idx].paid = max(0, state.debts[idx].paid - entry.amount)
        }
        if revertPocket {
            if !didRemoveFromHistory, state.txs.contains(where: { $0.id == entry.id }) {
                deleteTransaction(id: entry.id)
                return
            }
            if let pid = entry.pocketId, !pid.isEmpty,
               let matched = sortedTxs.first(where: {
                   $0.date == entry.date &&
                   $0.pocketId == pid &&
                   abs($0.amount - entry.amount) < 0.01 &&
                   $0.title.lowercased().contains(debt.name.lowercased())
               }) {
                deleteTransaction(id: matched.id)
                return
            }
        }
        persistAndMaybePush()
    }

    func reopenDebt(id: String, reopenAmount: Double? = nil) {
        guard let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        state.debts[idx].paid = 0
        if let amt = reopenAmount, amt > 0 {
            state.debts[idx].amount = amt
        } else if state.debts[idx].amount <= 0, let lastAmt = state.debts[idx].history?.first?.amount, lastAmt > 0 {
            state.debts[idx].amount = lastAmt
        }
        persistAndMaybePush()
    }

    func deleteDebt(id: String) {
        state.debts.removeAll { $0.id == id }
        hasPendingIntentionalDeletion = true
        persistAndMaybePush()
    }

    // MARK: - Optional Google Sheet Sync (Safe Sheet-First Guard)

    func initialSyncIfConfigured() async {
        if hasCloudSync {
            await pullFromGoogleSheet()
        }
    }

    func checkForSideStoreUpdate() async {
        let feedStr = "https://achitaact.github.io/kura-ios/source.json?_t=\(Int(Date().timeIntervalSince1970))"
        guard let url = URL(string: feedStr) else { return }
        do {
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.timeoutInterval = 4.5
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let apps = json["apps"] as? [[String: Any]],
                  let firstApp = apps.first else { return }
            let remoteVersion: String? = {
                if let v = firstApp["version"] as? String, !v.isEmpty { return v }
                if let versions = firstApp["versions"] as? [[String: Any]],
                   let v = versions.first?["version"] as? String, !v.isEmpty { return v }
                return nil
            }()
            guard let remote = remoteVersion else { return }
            let current = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.7.0"
            if isVersion(remote, newerThan: current) {
                self.availableAppUpdateVersion = remote
            } else {
                self.availableAppUpdateVersion = nil
            }
        } catch {
            // Silent offline fallback so launch never blocks
        }
    }

    private func isVersion(_ lhs: String, newerThan rhs: String) -> Bool {
        let a = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let b = rhs.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    func pullFromGoogleSheet(timeout: TimeInterval = 25) async {
        let base = gasURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return }
        isSyncing = true
        defer { isSyncing = false }

        let sep = base.contains("?") ? "&" : "?"
        let encodedPin = gasPIN.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlStr = "\(base)\(sep)api=1&mode=state&pin=\(encodedPin)&_t=\(Int(Date().timeIntervalSince1970))"
        guard let url = URL(string: urlStr) else {
            lastSyncMessage = isThai ? "URL ไม่ถูกต้อง" : "Invalid URL"
            return
        }

        do {
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.timeoutInterval = timeout
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                lastSyncMessage = isThai ? "ข้อมูลตอบกลับไม่ถูกต้อง" : "Invalid response"
                return
            }
            if let ok = json["ok"] as? Bool, !ok {
                lastSyncMessage = (json["error"] as? String) ?? "Sync error"
                return
            }
            if let remoteState = json["state"] as? [String: Any] {
                self.rawCloudState = remoteState
                let stateData = try JSONSerialization.data(withJSONObject: remoteState)
                let decoded = try JSONDecoder().decode(KuraLocalState.self, from: stateData)
                var mergedState = decoded
                // Guard against blank/0-amount ghost rows synced from empty Google Sheet rows
                mergedState.txs = mergedState.txs.filter { tx in
                    let isGhostZero = abs(tx.amount) < 0.0001
                        && (tx.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && (tx.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || tx.title == "รายรับ"
                            || tx.title == "Income"
                            || tx.pocketId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    return !isGhostZero
                }
                // Guard against GAS default "p1" fallback on Bills (preserve user-chosen pockets across syncs)
                mergedState.bills = normalizeBillPockets(mergedState.bills)
                if !decoded.customTags.isEmpty && !self.hasPendingIntentionalDeletion {
                    let filteredRemote = decoded.customTags.filter { !self.hiddenTags.contains($0.hashtag.lowercased()) }
                    self.customTags = filteredRemote
                    if let data = try? JSONEncoder().encode(filteredRemote) {
                        UserDefaults.standard.set(data, forKey: "kura_custom_tags")
                    }
                } else if !self.customTags.isEmpty {
                    mergedState.customTags = self.customTags
                }
                if self.startHidden {
                    mergedState.privacy = true
                }
                createLocalBackupSnapshot(reason: isThai ? "ก่อนซิงก์จาก Sheet" : "Pre-Sheet Pull")
                self.state = mergedState
                self.hasHydratedFromCloud = true
                self.hasPendingIntentionalDeletion = false
                saveLocal()
                refreshBillNotificationsIfEnabled()
                lastSyncMessage = isThai ? "ดึงข้อมูลจาก Google Sheet สำเร็จ (\(decoded.pockets.count) กระเป๋า, \(decoded.txs.count) รายการ)" : "Pulled from Sheet (\(decoded.pockets.count) pockets, \(decoded.txs.count) txs)"
                showSyncToast(isThai ? "ซิงก์ข้อมูลสำเร็จ ✓ (\(decoded.txs.count) รายการ)" : "Synced successfully ✓")
            }
        } catch {
            lastSyncMessage = (isThai ? "ดึงข้อมูลไม่สำเร็จ: " : "Pull failed: ") + error.localizedDescription
        }
    }

    func pushToGoogleSheet() async {
        guard sheetSyncEnabled else {
            lastSyncMessage = isThai ? "ปิดการซิงก์ Google Sheet อยู่" : "Google Sheet sync is disabled"
            return
        }
        guard !readOnlySheetSync else {
            lastSyncMessage = isThai ? "โหมดอ่านอย่างเดียวเปิดอยู่ — บันทึกเฉพาะในเครื่องเพื่อความปลอดภัย" : "Read-Only Test Mode active — saved locally only"
            return
        }
        let base = gasURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, let url = URL(string: base) else { return }
        guard hasHydratedFromCloud, !rawCloudState.isEmpty else {
            lastSyncMessage = isThai ? "กรุณากด 'ดึงจาก Sheet' ก่อนส่งข้อมูลขึ้นทุกครั้ง" : "Please Pull from Sheet before pushing"
            return
        }
        // Push Sanity Check Guard: never allow accidental wipe of pockets or >80% tx loss
        let remotePocketsCount = (rawCloudState["pockets"] as? [Any])?.count ?? 0
        let remoteTxsCount = (rawCloudState["txs"] as? [Any])?.count ?? 0
        if remotePocketsCount > 0 && state.pockets.isEmpty {
            lastSyncMessage = isThai ? "ระบบป้องกันทำงาน: หยุดการส่งเพราะไม่พบข้อมูลกระเป๋าในเครื่อง" : "Safety Guard: Blocked push with empty pockets"
            return
        }
        if remoteTxsCount >= 20 && Double(state.txs.count) < Double(remoteTxsCount) * 0.2 {
            lastSyncMessage = isThai ? "ระบบป้องกันทำงาน: จำนวนรายการลดลงผิดปกติ จึงยังไม่เขียนทับ Sheet" : "Safety Guard: Blocked push due to sudden tx drop"
            return
        }
        createLocalBackupSnapshot(reason: isThai ? "ก่อนส่งขึ้น Sheet" : "Pre-Sheet Push")
        isSyncing = true
        defer { isSyncing = false }

        do {
            let localData = try JSONEncoder().encode(state)
            let localDict = (try JSONSerialization.jsonObject(with: localData) as? [String: Any]) ?? [:]
            var merged = rawCloudState
            for (k, v) in localDict {
                merged[k] = v
            }
            rawCloudState = merged

            // Pass force = true only when the user intentionally deleted records locally (guarded by Sanity Check above).
            let allowForce = hasPendingIntentionalDeletion
            let payload: [String: Any] = [
                "action": "saveFullState",
                "pin": gasPIN,
                "args": [merged, allowForce]
            ]
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.timeoutInterval = 25
            req.httpBody = try JSONSerialization.data(withJSONObject: payload)
            let (respData, httpResp) = try await URLSession.shared.data(for: req)
            if let http = httpResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                lastSyncMessage = isThai ? "ส่งข้อมูลไม่สำเร็จ (HTTP \(http.statusCode))" : "Push failed (HTTP \(http.statusCode))"
                return
            }
            if let resp = try? JSONSerialization.jsonObject(with: respData) as? [String: Any] {
                if let ok = resp["ok"] as? Bool, !ok {
                    let errMsg = (resp["error"] as? String) ?? (isThai ? "เซิร์ฟเวอร์ปฏิเสธการบันทึก" : "Server rejected save")
                    lastSyncMessage = (isThai ? "ส่งข้อมูลไม่สำเร็จ: " : "Push failed: ") + errMsg
                    return
                }
                if let skipped = resp["staleClientSkipped"] as? Bool, skipped {
                    lastSyncMessage = isThai ? "พบข้อมูลใหม่กว่าใน Sheet — กำลังดึงข้อมูลล่าสุดมาอัปเดต..." : "Newer data on Sheet — pulling latest..."
                    isSyncing = false
                    await pullFromGoogleSheet()
                    return
                }
            }
            hasPendingIntentionalDeletion = false
            lastSyncMessage = isThai ? "บันทึกขึ้น Google Sheet แล้ว" : "Saved to Google Sheet"
            showSyncToast(isThai ? "บันทึกขึ้น Google Sheet สำเร็จ ✓" : "Saved to Sheet ✓")
        } catch {
            lastSyncMessage = (isThai ? "ส่งข้อมูลไม่สำเร็จ: " : "Push failed: ") + error.localizedDescription
        }
    }
}
