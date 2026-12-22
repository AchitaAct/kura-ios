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

    var totalBalance: Double {
        state.pockets.filter { !($0.hidden ?? false) }.reduce(0) { $0 + $1.balance }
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

    // MARK: - Transactions & Pockets

    func logTransaction(title: String, amount: Double, type: KuraTxType, pocketId: String, toPocketId: String? = nil, date: Date = Date(), note: String? = nil) {
        guard amount > 0 else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let tx = KuraTransaction(
            id: "t_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            date: KuraDateHelper.isoString(from: date),
            title: cleanTitle.isEmpty ? type.label(isThai: isThai) : cleanTitle,
            amount: amount,
            type: type.rawValue,
            pocketId: pocketId,
            toPocketId: type == .transfer ? toPocketId : nil,
            note: note
        )
        state.txs.insert(tx, at: 0)

        if let idx = state.pockets.firstIndex(where: { $0.id == pocketId }) {
            switch type {
            case .expense:
                state.pockets[idx].balance -= amount
            case .income:
                state.pockets[idx].balance += amount
            case .transfer:
                state.pockets[idx].balance -= amount
                if let toId = toPocketId, let toIdx = state.pockets.firstIndex(where: { $0.id == toId }) {
                    state.pockets[toIdx].balance += amount
                }
            }
        }
        persistAndMaybePush()
    }

    func deleteTransaction(id: String) {
        guard let idx = state.txs.firstIndex(where: { $0.id == id }) else { return }
        let tx = state.txs.remove(at: idx)
        if let pIdx = state.pockets.firstIndex(where: { $0.id == tx.pocketId }) {
            if tx.type == "expense" { state.pockets[pIdx].balance += tx.amount }
            else if tx.type == "income" { state.pockets[pIdx].balance -= tx.amount }
            else if tx.type == "transfer" {
                state.pockets[pIdx].balance += tx.amount
                if let toId = tx.toPocketId, let tIdx = state.pockets.firstIndex(where: { $0.id == toId }) {
                    state.pockets[tIdx].balance -= tx.amount
                }
            }
        }
        persistAndMaybePush()
    }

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
            goalTarget: goalTarget,
            budgetLimit: budgetLimit
        )
        state.pockets.append(p)
        persistAndMaybePush()
    }

    // MARK: - Bills

    func addBill(name: String, amount: Double, dueDay: Int, pocketId: String?, color: String = "#F59E0B") {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let bill = KuraBill(
            id: "b_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: amount,
            dueDay: min(31, max(1, dueDay)),
            cycle: "monthly",
            pocketId: pocketId,
            lastPaidMonth: nil,
            color: color
        )
        state.bills.append(bill)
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

    func deleteBill(id: String) {
        state.bills.removeAll { $0.id == id }
        persistAndMaybePush()
    }

    // MARK: - Shopping

    func addShoppingItem(name: String, amount: Double, pocketId: String?) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let item = KuraShoppingItem(
            id: "s_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: max(0, amount),
            pocketId: pocketId,
            bought: false
        )
        state.shopping.insert(item, at: 0)
        persistAndMaybePush()
    }

    func toggleShoppingBought(id: String, recordTransaction: Bool = false) {
        guard let idx = state.shopping.firstIndex(where: { $0.id == id }) else { return }
        state.shopping[idx].bought.toggle()
        let item = state.shopping[idx]
        if recordTransaction && item.bought && item.amount > 0, let pid = item.pocketId ?? state.pockets.first?.id {
            logTransaction(title: item.name, amount: item.amount, type: .expense, pocketId: pid, note: "Shopping")
        } else {
            persistAndMaybePush()
        }
    }

    func deleteShoppingItem(id: String) {
        state.shopping.removeAll { $0.id == id }
        persistAndMaybePush()
    }

    // MARK: - Debts

    func addDebt(name: String, amount: Double, direction: String, pocketId: String?) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        let debt = KuraDebt(
            id: "d_" + String(Int(Date().timeIntervalSince1970 * 1000)),
            name: clean,
            amount: amount,
            paid: 0,
            direction: direction,
            rawType: direction == "owed" ? "receivable" : "owe",
            pocketId: pocketId
        )
        state.debts.append(debt)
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
