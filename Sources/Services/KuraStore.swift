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
    @Published var isSyncing: Bool = false
    @Published var lastSyncMessage: String = ""
    @Published var hasHydratedFromCloud: Bool = false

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
        loadLocal()
    }

    var isThai: Bool { state.lang != "en" }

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

    var unpaidMonthlyBillsTotal: Double {
        let mk = KuraDateHelper.currentMonthKey()
        return state.bills
            .filter { !$0.isYearly && $0.lastPaidMonth != mk }
            .reduce(0) { $0 + $1.amount }
    }

    var daysRemainingInMonth: Int {
        KuraDateHelper.daysRemainingInMonth()
    }

    /// Safe-to-spend pool: visible non-goal pockets minus unpaid monthly bills (falls back to totalBalance minus bills if all pockets are goals).
    var safeToSpendPool: Double {
        let spendingPockets = visiblePockets.filter { ($0.goalTarget ?? 0) <= 0 && $0.role != "goal" }
        let base = spendingPockets.isEmpty ? totalBalance : spendingPockets.reduce(0) { $0 + $1.balance }
        return max(0, base - unpaidMonthlyBillsTotal)
    }

    var safeToSpendDaily: Double {
        safeToSpendPool / Double(max(1, daysRemainingInMonth))
    }

    var safeToSpendWeekly: Double {
        min(safeToSpendPool, safeToSpendDaily * 7.0)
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

    func togglePrivacy() {
        state.privacy.toggle()
        saveLocal()
    }

    func toggleLanguage() {
        state.lang = isThai ? "en" : "th"
        saveLocal()
    }

    func exportJSONString() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(state),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    // MARK: - Transactions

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
        let tx = KuraTransaction(
            id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)) + "_" + String(Int.random(in: 100...999)),
            date: KuraDateHelper.isoString(from: date),
            title: cleanTitle.isEmpty ? type.label(isThai: isThai) : cleanTitle,
            amount: amount,
            type: type.rawValue,
            pocketId: pocketId,
            toPocketId: type == .transfer ? toPocketId : nil,
            note: (cleanNote?.isEmpty ?? true) ? nil : cleanNote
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

    func updatePocket(id: String, name: String, balance: Double? = nil, color: String, icon: String, role: String, goalTarget: Double, budgetLimit: Double, hidden: Bool = false) {
        guard let idx = state.pockets.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        state.pockets[idx].name = clean
        if let balance { state.pockets[idx].balance = balance }
        state.pockets[idx].color = color
        state.pockets[idx].icon = icon
        state.pockets[idx].role = role
        state.pockets[idx].hidden = hidden
        state.pockets[idx].goalTarget = goalTarget > 0 ? goalTarget : nil
        state.pockets[idx].budgetLimit = budgetLimit > 0 ? budgetLimit : nil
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

        // Apply fixed rules first, then percentage rules on totalAmount (capped by remaining)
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
        persistAndMaybePush()
    }

    func markBillPaid(id: String) {
        guard let idx = state.bills.firstIndex(where: { $0.id == id }) else { return }
        let bill = state.bills[idx]
        state.bills[idx].lastPaidMonth = KuraDateHelper.currentMonthKey()
        if let pid = bill.pocketId ?? state.pockets.first?.id {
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
        persistAndMaybePush()
    }

    // MARK: - Shopping & Purchase History

    func addShoppingItem(name: String, amount: Double, pocketId: String?, note: String? = nil, category: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let item = KuraShoppingItem(
            id: "s_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: max(0, amount),
            pocketId: pocketId,
            bought: false,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note,
            category: (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category
        )
        state.shopping.insert(item, at: 0)
        persistAndMaybePush()
    }

    func updateShoppingItem(id: String, name: String, amount: Double, pocketId: String?, note: String?, category: String?) {
        guard let idx = state.shopping.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        state.shopping[idx].name = clean
        state.shopping[idx].amount = max(0, amount)
        state.shopping[idx].pocketId = pocketId
        state.shopping[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        state.shopping[idx].category = (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category
        persistAndMaybePush()
    }

    func toggleShoppingBought(id: String, recordTransaction: Bool = false) {
        guard let idx = state.shopping.firstIndex(where: { $0.id == id }) else { return }
        state.shopping[idx].bought.toggle()
        let item = state.shopping[idx]
        if recordTransaction && item.bought && item.amount > 0 {
            let hist = KuraPurchaseHistory(
                id: "ph_" + String(Int(Date().timeIntervalSince1970 * 1000)),
                date: KuraDateHelper.todayISO(),
                name: item.name,
                price: item.amount,
                category: item.category,
                note: item.note
            )
            state.purchaseHistory.insert(hist, at: 0)
            if let pid = item.pocketId ?? state.pockets.first?.id {
                logTransaction(title: item.name, amount: item.amount, type: .expense, pocketId: pid, note: "Shopping")
                return
            }
        }
        persistAndMaybePush()
    }

    func deleteShoppingItem(id: String) {
        state.shopping.removeAll { $0.id == id }
        persistAndMaybePush()
    }

    func addPurchaseHistory(name: String, price: Double, date: Date = Date(), category: String? = nil, note: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, price >= 0 else { return }
        let item = KuraPurchaseHistory(
            id: "ph_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            date: KuraDateHelper.isoString(from: date),
            name: clean,
            price: price,
            category: (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        )
        state.purchaseHistory.insert(item, at: 0)
        persistAndMaybePush()
    }

    func updatePurchaseHistory(id: String, name: String, price: Double, date: Date, category: String?, note: String?) {
        guard let idx = state.purchaseHistory.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        state.purchaseHistory[idx].name = clean
        state.purchaseHistory[idx].price = max(0, price)
        state.purchaseHistory[idx].date = KuraDateHelper.isoString(from: date)
        state.purchaseHistory[idx].category = (category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : category
        state.purchaseHistory[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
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

    func deletePortfolioItem(id: String) {
        state.portfolio.removeAll { $0.id == id }
        persistAndMaybePush()
    }

    // MARK: - Debts

    func addDebt(name: String, amount: Double, direction: String, pocketId: String?, note: String? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let debt = KuraDebt(
            id: "d_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: amount,
            paid: 0,
            direction: direction,
            rawType: direction == "owed" ? "receivable" : "owe",
            pocketId: pocketId,
            note: (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        )
        state.debts.append(debt)
        persistAndMaybePush()
    }

    func updateDebt(id: String, name: String, amount: Double, direction: String, pocketId: String?, note: String?) {
        guard let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        state.debts[idx].name = clean
        state.debts[idx].amount = amount
        state.debts[idx].direction = direction
        state.debts[idx].rawType = direction == "owed" ? "receivable" : "owe"
        state.debts[idx].pocketId = pocketId
        state.debts[idx].note = (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? nil : note
        persistAndMaybePush()
    }

    func recordDebtPayment(id: String, paymentAmount: Double, pocketId: String?) {
        guard paymentAmount > 0, let idx = state.debts.firstIndex(where: { $0.id == id }) else { return }
        let debt = state.debts[idx]
        let applied = min(debt.remaining, paymentAmount)
        state.debts[idx].paid += applied
        if let pid = pocketId ?? debt.pocketId ?? state.pockets.first?.id {
            let txType: KuraTxType = (debt.direction == "owed") ? .income : .expense
            let prefix = (debt.direction == "owed") ? (isThai ? "รับคืน: " : "Received: ") : (isThai ? "คืนหนี้: " : "Repay: ")
            logTransaction(title: prefix + debt.name, amount: applied, type: txType, pocketId: pid, note: "Debt")
        } else {
            persistAndMaybePush()
        }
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

    func pullFromGoogleSheet() async {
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
            req.timeoutInterval = 25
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
                self.state = decoded
                self.hasHydratedFromCloud = true
                saveLocal()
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
