import Foundation

enum KuraTxType: String, Codable, CaseIterable, Identifiable {
    case expense
    case income
    case transfer

    var id: String { rawValue }

    func label(isThai: Bool) -> String {
        switch self {
        case .expense: return isThai ? "รายจ่าย" : "Expense"
        case .income: return isThai ? "รายรับ" : "Income"
        case .transfer: return isThai ? "โอนย้าย" : "Transfer"
        }
    }
}

struct KuraPocket: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var balance: Double
    var color: String
    var icon: String?
    var role: String?
    var hidden: Bool?
    var goalTarget: Double?
    var budgetLimit: Double?
}

struct KuraTransaction: Identifiable, Codable, Hashable {
    var id: String
    var date: String
    var title: String
    var amount: Double
    var type: String
    var pocketId: String
    var toPocketId: String?
    var note: String?
    var time: String?
}

struct KuraPreset: Identifiable, Codable, Hashable {
    var id: String
    var label: String
    var amount: Double
    var pocketId: String
    var type: String
}

struct KuraGoal: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var current: Double
    var target: Double
    var color: String?
}

struct KuraBudget: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var spent: Double?
    var limit: Double
    var color: String?
    var pocketId: String?
}

struct KuraLocalState: Codable {
    var lang: String = "th"
    var dark: Bool = true
    var hideDecimals: Bool = false
    var privacy: Bool = false
    var pockets: [KuraPocket] = KuraLocalState.defaultPockets
    var txs: [KuraTransaction] = KuraLocalState.defaultTxs
    var presets: [KuraPreset] = KuraLocalState.defaultPresets
    var goals: [KuraGoal] = []
    var budgets: [KuraBudget] = []

    static let defaultPockets: [KuraPocket] = [
        KuraPocket(id: "p1", name: "เงินสำรองฉุกเฉิน", balance: 18500, color: "#10B981", icon: "shield", role: "goal", hidden: false, goalTarget: 50000, budgetLimit: 0),
        KuraPocket(id: "p2", name: "เงินออม", balance: 9400, color: "#EC4899", icon: "piggy-bank", role: "goal", hidden: false, goalTarget: 20000, budgetLimit: 0),
        KuraPocket(id: "p3", name: "ค่าใช้จ่ายประจำวัน", balance: 2450, color: "#8B5CF6", icon: "utensils", role: "budget", hidden: false, goalTarget: 0, budgetLimit: 4000),
        KuraPocket(id: "p4", name: "บิลและรายเดือน", balance: 1580, color: "#F59E0B", icon: "receipt", role: "budget", hidden: false, goalTarget: 0, budgetLimit: 2500),
        KuraPocket(id: "p5", name: "ค่าเดินทาง", balance: 820, color: "#0EA5E9", icon: "car", role: "general", hidden: false, goalTarget: 0, budgetLimit: 0)
    ]

    static let defaultPresets: [KuraPreset] = [
        KuraPreset(id: "pr1", label: "ข้าว 65", amount: 65, pocketId: "p3", type: "expense"),
        KuraPreset(id: "pr2", label: "กาแฟ 55", amount: 55, pocketId: "p3", type: "expense"),
        KuraPreset(id: "pr3", label: "เดินทาง 45", amount: 45, pocketId: "p5", type: "expense")
    ]

    static let defaultTxs: [KuraTransaction] = [
        KuraTransaction(id: "t1", date: KuraDateHelper.todayISO(), title: "เติมเงินรายเดือน", amount: 15000, type: "income", pocketId: "p1"),
        KuraTransaction(id: "t2", date: KuraDateHelper.todayISO(), title: "อาหารกลางวัน", amount: 120, type: "expense", pocketId: "p3")
    ]
}

enum KuraDateHelper {
    static func todayISO() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    static func isoString(from date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func formatMoney(_ value: Double, hideDecimals: Bool, masked: Bool) -> String {
        if masked { return "••••••" }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = hideDecimals ? 0 : 2
        f.maximumFractionDigits = hideDecimals ? 0 : 2
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}
