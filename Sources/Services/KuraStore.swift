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

    /// Lossless backup of the full remote JSON object so pushing from Phase 1 never drops bills/debts/shopping/etc.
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

    var hasCloudSync: Bool {
        !gasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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

    func togglePrivacy() {
        state.privacy.toggle()
        saveLocal()
    }

    func toggleLanguage() {
        state.lang = isThai ? "en" : "th"
        saveLocal()
    }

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
        saveLocal()
        if hasCloudSync {
            Task { await pushToGoogleSheet() }
        }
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
        saveLocal()
        if hasCloudSync {
            Task { await pushToGoogleSheet() }
        }
    }

    func addPocket(name: String, balance: Double, color: String, icon: String = "wallet") {
        let p = KuraPocket(
            id: "p_" + String(Int(Date().timeIntervalSince1970)),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            balance: balance,
            color: color,
            icon: icon,
            role: "general",
            hidden: false,
            goalTarget: 0,
            budgetLimit: 0
        )
        state.pockets.append(p)
        saveLocal()
        if hasCloudSync {
            Task { await pushToGoogleSheet() }
        }
    }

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
            req.timeoutInterval = 20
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
                saveLocal()
                lastSyncMessage = isThai ? "ซิงก์จาก Google Sheet สำเร็จ" : "Synced from Google Sheet"
            }
        } catch {
            lastSyncMessage = (isThai ? "ดึงข้อมูลไม่สำเร็จ: " : "Pull failed: ") + error.localizedDescription
        }
    }

    func pushToGoogleSheet() async {
        let base = gasURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, let url = URL(string: base) else { return }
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

            let payload: [String: Any] = [
                "action": "saveFullState",
                "pin": gasPIN,
                "args": [merged, true]
            ]
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.timeoutInterval = 22
            req.httpBody = try JSONSerialization.data(withJSONObject: payload)
            _ = try await URLSession.shared.data(for: req)
            lastSyncMessage = isThai ? "บันทึกขึ้น Google Sheet แล้ว" : "Saved to Google Sheet"
        } catch {
            lastSyncMessage = (isThai ? "ส่งข้อมูลไม่สำเร็จ: " : "Push failed: ") + error.localizedDescription
        }
    }
}
