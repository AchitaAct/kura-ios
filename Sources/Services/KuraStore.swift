import Foundation
import SwiftUI

@MainActor
final class KuraStore: ObservableObject {
    @Published var state: KuraLocalState = KuraLocalState()
    @Published var gasURL: String {
        didSet { UserDefaults.standard.set(gasURL, forKey: "kura_gas_url") }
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

    // MARK: - Kura Web v4 Appearance, Locale & Safe-to-Spend Preferences
    /// "clear" (0%) | "balanced" (50%) | "solid" (100%)
    @Published var glassOpacityLevel: String {
        didSet { UserDefaults.standard.set(glassOpacityLevel, forKey: "kura_glass_opacity") }
    }
    @Published var fontScaleLarge: Bool {
        didSet { UserDefaults.standard.set(fontScaleLarge, forKey: "kura_font_large") }
    }
    @Published var auroraGlowEnabled: Bool {
        didSet { UserDefaults.standard.set(auroraGlowEnabled, forKey: "kura_aurora_glow") }
    }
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
    @Published var hasHydratedFromCloud: Bool = false
    @Published var availableAppUpdateVersion: String? = nil

    /// Lossless backup of the full remote JSON object so pushing never drops extra v3/v4 fields.
    private var rawCloudState: [String: Any] = [:]

    private var localFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("kura_local_state.json")
    }

    init() {
        self.gasURL = UserDefaults.standard.string(forKey: "kura_gas_url") ?? ""
        self.gasPIN = UserDefaults.standard.string(forKey: "kura_gas_pin") ?? ""
        self.appearanceMode = UserDefaults.standard.string(forKey: "kura_appearance") ?? "dark"
        self.billNotificationsEnabled = UserDefaults.standard.bool(forKey: "kura_bill_notifs")
        self.glassOpacityLevel = UserDefaults.standard.string(forKey: "kura_glass_opacity") ?? "clear"
        self.fontScaleLarge = UserDefaults.standard.bool(forKey: "kura_font_large")
        self.auroraGlowEnabled = UserDefaults.standard.object(forKey: "kura_aurora_glow") as? Bool ?? true
        self.useBuddhistEra = UserDefaults.standard.object(forKey: "kura_buddhist_era") as? Bool ?? true
        self.use24HourTime = UserDefaults.standard.object(forKey: "kura_24h_time") as? Bool ?? true
        self.startHidden = UserDefaults.standard.bool(forKey: "kura_start_hidden")
        self.primaryAccentHex = UserDefaults.standard.string(forKey: "kura_primary_accent") ?? "#EA580C"

        if let stsData = UserDefaults.standard.data(forKey: "kura_sts_config"),
           let decodedSTS = try? JSONDecoder().decode(KuraSafeToSpendConfig.self, from: stsData) {
            self.safeToSpendConfig = decodedSTS
        } else {
            self.safeToSpendConfig = KuraSafeToSpendConfig()
        }

        loadLocal()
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

    var visiblePockets: [KuraPocket] {
        state.pockets.filter { !($0.hidden ?? false) }
    }

    var totalBalance: Double {
        visiblePockets.reduce(0) { $0 + $1.balance }
    }

    /// Computes estimated balance at the end of a historical month key by reversing later months' net flows.
    func historicalBalance(forMonthKey mk: String) -> Double {
        let cur = KuraDateHelper.currentMonthKey()
        if mk >= cur { return totalBalance }
        var bal = totalBalance
        for tx in state.txs {
            let txMonth = KuraDateHelper.monthKey(from: tx.date)
            if txMonth > mk {
                if tx.type == "income" {
                    bal -= tx.amount
                } else if tx.type == "expense" {
                    bal += tx.amount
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

    /// Net debt position: receivable (owed to you) minus payable (you owe).
    var debtsNetSummary: Double {
        let receivable = state.debts.filter { !$0.isSettled && $0.direction == "owed" }.reduce(0) { $0 + $1.remaining }
        let payable = state.debts.filter { !$0.isSettled && $0.direction != "owed" }.reduce(0) { $0 + $1.remaining }
        return receivable - payable
    }

    var activeDebtsCount: Int {
        state.debts.filter { !$0.isSettled }.count
    }

    /// Extracts unique #hashtag tokens from transaction titles and notes for quick filtering.
    var allHashtags: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tx in sortedTxs {
            let combined = tx.title + " " + (tx.note ?? "")
            let words = combined.components(separatedBy: CharacterSet.whitespacesAndNewlines)
            for w in words where w.hasPrefix("#") && w.count > 1 {
                let tag = w.trimmingCharacters(in: CharacterSet(charactersIn: ",.;:()[]"))
                if tag.count > 1 && !seen.contains(tag.lowercased()) {
                    seen.insert(tag.lowercased())
                    result.append(tag)
                }
            }
        }
        return Array(result.prefix(12))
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
        case "weekly":
            return isThai ? "รายสัปดาห์ (7 วัน)" : "Weekly (7d)"
        case "target_date":
            return isThai ? "ถึงวันที่กำหนด (\(safeToSpendDays) วัน)" : "To Target (\(safeToSpendDays)d)"
        default:
            return isThai ? "ถึงสิ้นเดือน (\(safeToSpendDays) วัน)" : "To Month End (\(safeToSpendDays)d)"
        }
    }

    /// Transactions sorted newest-first by ISO date, then time, then ID/recency.
    var sortedTxs: [KuraTransaction] {
        state.txs.enumerated().sorted { a, b in
            if a.element.date != b.element.date {
                return a.element.date > b.element.date
            }
            let ta = a.element.time ?? ""
            let tb = b.element.time ?? ""
            if ta != tb {
                return ta > tb
            }
            if a.element.id != b.element.id {
                return a.element.id > b.element.id
            }
            return a.offset < b.offset
        }.map(\.element)
    }

    var hasCloudSync: Bool {
        !gasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func pocketName(for id: String?) -> String {
        guard let id else { return "-" }
        return state.pockets.first(where: { $0.id == id })?.name ?? "-"
    }

    func pocket(for id: String?) -> KuraPocket? {
        guard let id else { return nil }
        return state.pockets.first(where: { $0.id == id })
    }

    func loadLocal() {
        guard let data = try? Data(contentsOf: localFileURL),
              let decoded = try? JSONDecoder().decode(KuraLocalState.self, from: data) else {
            return
        }
        self.state = decoded
    }

    func saveLocal() {
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: localFileURL, options: .atomic)
        }
    }

    private func persistAndMaybePush() {
        saveLocal()
        if hasCloudSync && hasHydratedFromCloud {
            Task { await pushToGoogleSheet() }
        }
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
            if let wrapper = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let nestedState = wrapper["state"] as? [String: Any] {
                let nestedData = try JSONSerialization.data(withJSONObject: nestedState)
                let decoded = try JSONDecoder().decode(KuraLocalState.self, from: nestedData)
                self.state = decoded
                persistAndMaybePush()
                return (true, isThai ? "นำเข้าข้อมูลสำเร็จ (\(decoded.pockets.count) กระเป๋า, \(decoded.txs.count) รายการ)" : "Imported \(decoded.pockets.count) pockets, \(decoded.txs.count) txs")
            }
            let decoded = try JSONDecoder().decode(KuraLocalState.self, from: data)
            self.state = decoded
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
                state.pockets[idx].balance -= tx.amount * multiplier
                if let toId = tx.toPocketId, let toIdx = state.pockets.firstIndex(where: { $0.id == toId }) {
                    state.pockets[toIdx].balance += tx.amount * multiplier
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
        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "HH:mm"
        let tx = KuraTransaction(
            id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)) + "_" + String(Int.random(in: 100...999)),
            date: KuraDateHelper.isoString(from: date),
            title: cleanTitle.isEmpty ? type.label(isThai: isThai) : cleanTitle,
            amount: amount,
            type: type.rawValue,
            pocketId: pocketId,
            toPocketId: type == .transfer ? toPocketId : nil,
            note: (cleanNote?.isEmpty ?? true) ? nil : cleanNote,
            time: timeFmt.string(from: Date())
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
        let updated = KuraTransaction(
            id: oldTx.id,
            date: KuraDateHelper.isoString(from: date),
            title: cleanTitle.isEmpty ? type.label(isThai: isThai) : cleanTitle,
            amount: amount,
            type: type.rawValue,
            pocketId: pocketId,
            toPocketId: type == .transfer ? toPocketId : nil,
            note: (cleanNote?.isEmpty ?? true) ? nil : cleanNote,
            time: oldTx.time
        )
        state.txs[idx] = updated
        applyBalanceImpact(tx: updated, multiplier: 1.0)
        persistAndMaybePush()
    }

    func deleteTransaction(id: String) {
        guard let idx = state.txs.firstIndex(where: { $0.id == id }) else { return }
        let tx = state.txs.remove(at: idx)
        applyBalanceImpact(tx: tx, multiplier: -1.0)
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

    func deleteSplitRule(id: String) {
        state.splitRules.removeAll { $0.id == id }
        persistAndMaybePush()
    }

    func executeSplitIncome(totalAmount: Double, sourceTitle: String, date: Date = Date()) {
        guard totalAmount > 0, !state.splitRules.isEmpty else { return }
        let titleBase = sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = titleBase.isEmpty ? (isThai ? "แบ่งรายรับ" : "Split Income") : titleBase
        var remaining = totalAmount

        for rule in state.splitRules where rule.mode == "fixed" {
            let amt = min(remaining, max(0, rule.value))
            guard amt > 0 else { continue }
            remaining -= amt
            let tx = KuraTransaction(
                id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)) + "_" + String(Int.random(in: 100...999)),
                date: KuraDateHelper.isoString(from: date),
                title: prefix,
                amount: amt,
                type: KuraTxType.income.rawValue,
                pocketId: rule.pocketId,
                note: "Split"
            )
            state.txs.insert(tx, at: 0)
            applyBalanceImpact(tx: tx, multiplier: 1.0)
        }

        for rule in state.splitRules where rule.mode != "fixed" {
            let computed = (totalAmount * rule.value / 100.0)
            let amt = min(remaining, max(0, (computed * 100).rounded() / 100))
            guard amt > 0 else { continue }
            remaining -= amt
            let tx = KuraTransaction(
                id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)) + "_" + String(Int.random(in: 100...999)),
                date: KuraDateHelper.isoString(from: date),
                title: prefix,
                amount: amt,
                type: KuraTxType.income.rawValue,
                pocketId: rule.pocketId,
                note: "Split (\(Int(rule.value))%)"
            )
            state.txs.insert(tx, at: 0)
            applyBalanceImpact(tx: tx, multiplier: 1.0)
        }
        persistAndMaybePush()
    }

    // MARK: - Bills

    func addBill(name: String, amount: Double, dueDay: Int, dueText: String? = nil, cycle: String = "monthly", pocketId: String?, color: String = "#F59E0B", note: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let bill = KuraBill(
            id: "b_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: amount,
            dueDay: min(31, max(1, dueDay)),
            dueText: (dueText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : dueText,
            cycle: cycle,
            pocketId: pocketId,
            lastPaidMonth: nil,
            color: color,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        )
        state.bills.append(bill)
        refreshBillNotificationsIfEnabled()
        persistAndMaybePush()
    }

    func updateBill(id: String, name: String, amount: Double, dueDay: Int, dueText: String?, cycle: String, pocketId: String?, note: String?) {
        guard let idx = state.bills.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        state.bills[idx].name = clean
        state.bills[idx].amount = amount
        state.bills[idx].dueDay = min(31, max(1, dueDay))
        state.bills[idx].dueText = (dueText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : dueText
        state.bills[idx].cycle = cycle
        state.bills[idx].pocketId = pocketId
        state.bills[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        refreshBillNotificationsIfEnabled()
        persistAndMaybePush()
    }

    func markBillPaid(id: String, pocketId: String? = nil) {
        guard let idx = state.bills.firstIndex(where: { $0.id == id }) else { return }
        let bill = state.bills[idx]
        state.bills[idx].lastPaidMonth = KuraDateHelper.currentMonthKey()
        if let pid = pocketId ?? bill.pocketId ?? state.pockets.first?.id {
            logTransaction(title: bill.name, amount: bill.amount, type: .expense, pocketId: pid, note: "Bill")
        } else {
            persistAndMaybePush()
        }
    }

    func resetMonthlyBills() {
        for idx in state.bills.indices where !state.bills[idx].isYearly {
            state.bills[idx].lastPaidMonth = nil
        }
        persistAndMaybePush()
    }

    func deleteBill(id: String) {
        state.bills.removeAll { $0.id == id }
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
        state.shopping[idx].pocketId = pocketId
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
                paymentStatus: "paid",
                deliveryStatus: "delivered"
            )
            state.purchaseHistory.insert(hist, at: 0)
        }
        if deductFromPocket && item.amount > 0 {
            if let pid = pocketId ?? item.pocketId ?? state.pockets.first?.id {
                logTransaction(title: item.name, amount: item.amount, type: .expense, pocketId: pid, note: "Shopping")
                return
            }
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
        persistAndMaybePush()
    }

    func addPurchaseHistory(name: String, price: Double, sellPrice: Double? = nil, date: Date = Date(), category: String? = nil, note: String? = nil, paymentStatus: String? = nil, deliveryStatus: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, price >= 0 else { return }
        let cleanSell = (sellPrice ?? 0) > 0 ? sellPrice : nil
        let item = KuraPurchaseHistory(
            id: "ph_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            date: KuraDateHelper.isoString(from: date),
            name: clean,
            price: price,
            sellPrice: cleanSell,
            category: (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note,
            paymentStatus: paymentStatus,
            deliveryStatus: deliveryStatus
        )
        state.purchaseHistory.insert(item, at: 0)
        persistAndMaybePush()
    }

    func updatePurchaseHistory(id: String, name: String, price: Double, sellPrice: Double? = nil, date: Date, category: String?, note: String?, paymentStatus: String? = nil, deliveryStatus: String? = nil) {
        guard let idx = state.purchaseHistory.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        state.purchaseHistory[idx].name = clean
        state.purchaseHistory[idx].price = max(0, price)
        state.purchaseHistory[idx].sellPrice = (sellPrice ?? 0) > 0 ? sellPrice : nil
        state.purchaseHistory[idx].date = KuraDateHelper.isoString(from: date)
        state.purchaseHistory[idx].category = (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category
        state.purchaseHistory[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        if let paymentStatus { state.purchaseHistory[idx].paymentStatus = paymentStatus }
        if let deliveryStatus { state.purchaseHistory[idx].deliveryStatus = deliveryStatus }
        persistAndMaybePush()
    }

    func deletePurchaseHistory(id: String) {
        state.purchaseHistory.removeAll { $0.id == id }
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
        persistAndMaybePush()
    }

    // MARK: - Debts

    func addDebt(name: String, amount: Double, direction: String, pocketId: String?, note: String? = nil, rawType: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let resolvedType = rawType ?? (direction == "owed" ? "receivable" : "owe")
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
        state.debts[idx].direction = direction
        if let rawType {
            state.debts[idx].rawType = rawType
        } else {
            state.debts[idx].rawType = direction == "owed" ? "receivable" : "owe"
        }
        state.debts[idx].pocketId = pocketId
        state.debts[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        persistAndMaybePush()
    }

    func recordDebtPayment(id: String, paymentAmount: Double, pocketId: String?, affectPocket: Bool = true) {
        guard paymentAmount > 0, let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        let debt = state.debts[idx]
        let applied = min(debt.remaining, paymentAmount)
        state.debts[idx].paid += applied
        if affectPocket, let pid = pocketId ?? debt.pocketId ?? state.pockets.first?.id {
            let txType: KuraTxType = (debt.direction == "owed") ? .income : .expense
            let prefix = (debt.direction == "owed") ? (isThai ? "รับคืน: " : "Received: ") : (isThai ? "คืนหนี้: " : "Repay: ")
            logTransaction(title: prefix + debt.name, amount: applied, type: txType, pocketId: pid, note: "Debt")
        } else {
            persistAndMaybePush()
        }
    }

    func addDebtAmount(id: String, addedAmount: Double, affectPocket: Bool = false, pocketId: String? = nil) {
        guard addedAmount > 0, let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        let debt = state.debts[idx]
        state.debts[idx].amount += addedAmount
        if affectPocket, let pid = pocketId ?? debt.pocketId ?? state.pockets.first?.id {
            let txType: KuraTxType = (debt.direction == "owed") ? .expense : .income
            let prefix = (debt.direction == "owed") ? (isThai ? "ให้ยืมเพิ่ม: " : "Lent more: ") : (isThai ? "กู้เพิ่ม: " : "Borrowed more: ")
            logTransaction(title: prefix + debt.name, amount: addedAmount, type: txType, pocketId: pid, note: "Debt")
        } else {
            persistAndMaybePush()
        }
    }

    func reopenDebt(id: String) {
        guard let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        if state.debts[idx].paid >= state.debts[idx].amount {
            state.debts[idx].paid = 0
        }
        persistAndMaybePush()
    }

    func deleteDebt(id: String) {
        state.debts.removeAll { $0.id == id }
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
            let current = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.6.1"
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
                if self.startHidden {
                    mergedState.privacy = true
                }
                self.state = mergedState
                self.hasHydratedFromCloud = true
                saveLocal()
                refreshBillNotificationsIfEnabled()
                lastSyncMessage = isThai ? "ดึงข้อมูลจาก Google Sheet สำเร็จ (\(decoded.pockets.count) กระเป๋า, \(decoded.txs.count) รายการ)" : "Pulled from Sheet (\(decoded.pockets.count) pockets, \(decoded.txs.count) txs)"
            }
        } catch {
            lastSyncMessage = (isThai ? "ดึงข้อมูลไม่สำเร็จ: " : "Pull failed: ") + error.localizedDescription
        }
    }

    func pushToGoogleSheet() async {
        let base = gasURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, let url = URL(string: base) else { return }
        guard hasHydratedFromCloud, !rawCloudState.isEmpty else {
            lastSyncMessage = isThai ? "กรุณากด 'ดึงจาก Sheet' ก่อนส่งข้อมูลขึ้นทุกครั้ง" : "Please Pull from Sheet before pushing"
            return
        }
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

            // Always pass force = false so Code.gs stale-client protection guards Sheet rows.
            let payload: [String: Any] = [
                "action": "saveFullState",
                "pin": gasPIN,
                "args": [merged, false]
            ]
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.timeoutInterval = 25
            req.httpBody = try JSONSerialization.data(withJSONObject: payload)
            let (respData, _) = try await URLSession.shared.data(for: req)
            if let resp = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
               let skipped = resp["staleClientSkipped"] as? Bool, skipped {
                lastSyncMessage = isThai ? "พบข้อมูลใหม่กว่าใน Sheet — กำลังดึงข้อมูลล่าสุดมาอัปเดต..." : "Newer data on Sheet — pulling latest..."
                isSyncing = false
                await pullFromGoogleSheet()
                return
            }
            lastSyncMessage = isThai ? "บันทึกขึ้น Google Sheet แล้ว" : "Saved to Google Sheet"
        } catch {
            lastSyncMessage = (isThai ? "ส่งข้อมูลไม่สำเร็จ: " : "Push failed: ") + error.localizedDescription
        }
    }
}
