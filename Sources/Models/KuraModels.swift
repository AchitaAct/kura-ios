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

private func decodeFlexibleDouble<K: CodingKey>(_ c: KeyedDecodingContainer<K>, keys: [K], defaultValue: Double = 0) -> Double {
    for k in keys {
        if let v = try? c.decode(Double.self, forKey: k) { return v }
        if let v = try? c.decode(Int.self, forKey: k) { return Double(v) }
        if let s = try? c.decode(String.self, forKey: k) {
            let cleaned = s.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let v = Double(cleaned) { return v }
        }
    }
    return defaultValue
}

private func decodeFlexibleInt<K: CodingKey>(_ c: KeyedDecodingContainer<K>, keys: [K], defaultValue: Int = 1) -> Int {
    for k in keys {
        if let v = try? c.decode(Int.self, forKey: k) { return v }
        if let v = try? c.decode(Double.self, forKey: k) { return Int(v) }
        if let s = try? c.decode(String.self, forKey: k) {
            let digits = s.components(separatedBy: CharacterSet.decimalDigits.inverted).first(where: { !$0.isEmpty }) ?? ""
            if let v = Int(digits) { return v }
        }
    }
    return defaultValue
}

private func decodeFlexibleString<K: CodingKey>(_ c: KeyedDecodingContainer<K>, keys: [K], defaultValue: String = "") -> String {
    for k in keys {
        if let s = try? c.decode(String.self, forKey: k), !s.isEmpty { return s }
        if let n = try? c.decode(Int.self, forKey: k) { return String(n) }
    }
    return defaultValue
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

struct KuraBill: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var amount: Double
    var dueDay: Int
    var dueText: String?
    var cycle: String?
    var pocketId: String?
    var lastPaidMonth: String?
    var color: String?
    var note: String?

    init(id: String, name: String, amount: Double, dueDay: Int, dueText: String? = nil, cycle: String? = "monthly", pocketId: String? = nil, lastPaidMonth: String? = nil, color: String? = nil, note: String? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.dueDay = dueDay
        self.dueText = dueText
        self.cycle = cycle
        self.pocketId = pocketId
        self.lastPaidMonth = lastPaidMonth
        self.color = color
        self.note = note
    }

    enum CodingKeys: String, CodingKey {
        case id, name, title, amount, price, dueDay, dueDate, dueText, cycle, pocketId, lastPaidMonth, paid, color, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.name = decodeFlexibleString(c, keys: [.name, .title], defaultValue: "Bill")
        self.amount = decodeFlexibleDouble(c, keys: [.amount, .price], defaultValue: 0)
        self.dueDay = min(31, max(1, decodeFlexibleInt(c, keys: [.dueDay, .dueDate, .dueText], defaultValue: 1)))
        self.dueText = try? c.decode(String.self, forKey: .dueText)
        self.cycle = (try? c.decode(String.self, forKey: .cycle)) ?? "monthly"
        self.pocketId = try? c.decode(String.self, forKey: .pocketId)
        if let lpm = try? c.decode(String.self, forKey: .lastPaidMonth), !lpm.isEmpty {
            self.lastPaidMonth = lpm
        } else if let paidBool = try? c.decode(Bool.self, forKey: .paid), paidBool {
            self.lastPaidMonth = KuraDateHelper.currentMonthKey()
        } else {
            self.lastPaidMonth = nil
        }
        self.color = try? c.decode(String.self, forKey: .color)
        self.note = try? c.decode(String.self, forKey: .note)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(amount, forKey: .amount)
        try c.encode(dueDay, forKey: .dueDay)
        try c.encodeIfPresent(dueText, forKey: .dueText)
        try c.encodeIfPresent(cycle, forKey: .cycle)
        try c.encodeIfPresent(pocketId, forKey: .pocketId)
        try c.encodeIfPresent(lastPaidMonth, forKey: .lastPaidMonth)
        try c.encode(lastPaidMonth == KuraDateHelper.currentMonthKey(), forKey: .paid)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(note, forKey: .note)
    }
}

struct KuraShoppingItem: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var amount: Double
    var pocketId: String?
    var bought: Bool
    var note: String?
    var category: String?
    var phase: String?
    var priority: String?
    var timeline: String?

    init(id: String, name: String, amount: Double, pocketId: String? = nil, bought: Bool = false, note: String? = nil, category: String? = nil, phase: String? = nil, priority: String? = nil, timeline: String? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.pocketId = pocketId
        self.bought = bought
        self.note = note
        self.category = category
        self.phase = phase
        self.priority = priority
        self.timeline = timeline
    }

    enum CodingKeys: String, CodingKey {
        case id, name, title, amount, price, pocketId, bought, done, purchased, owned, note, spec, category, phase, priority, timeline
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.name = decodeFlexibleString(c, keys: [.name, .title], defaultValue: "Item")
        self.amount = decodeFlexibleDouble(c, keys: [.price, .amount], defaultValue: 0)
        self.pocketId = try? c.decode(String.self, forKey: .pocketId)
        self.bought = (try? c.decode(Bool.self, forKey: .bought))
            ?? (try? c.decode(Bool.self, forKey: .owned))
            ?? (try? c.decode(Bool.self, forKey: .done))
            ?? (try? c.decode(Bool.self, forKey: .purchased))
            ?? false
        self.note = (try? c.decode(String.self, forKey: .spec)) ?? (try? c.decode(String.self, forKey: .note))
        self.category = try? c.decode(String.self, forKey: .category)
        self.phase = try? c.decode(String.self, forKey: .phase)
        self.priority = try? c.decode(String.self, forKey: .priority)
        self.timeline = try? c.decode(String.self, forKey: .timeline)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(amount, forKey: .price)
        try c.encode(amount, forKey: .amount)
        try c.encodeIfPresent(pocketId, forKey: .pocketId)
        try c.encode(bought, forKey: .bought)
        try c.encode(bought, forKey: .owned)
        try c.encodeIfPresent(note, forKey: .spec)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(phase, forKey: .phase)
        try c.encodeIfPresent(priority, forKey: .priority)
        try c.encodeIfPresent(timeline, forKey: .timeline)
    }
}

struct KuraDebt: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var amount: Double
    var paid: Double
    var direction: String?
    var rawType: String?
    var pocketId: String?
    var note: String?

    var remaining: Double {
        max(0, amount - paid)
    }

    var isSettled: Bool {
        remaining <= 0.009
    }

    init(id: String, name: String, amount: Double, paid: Double = 0, direction: String? = "owe", rawType: String? = nil, pocketId: String? = nil, note: String? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.paid = paid
        self.direction = direction
        self.rawType = rawType
        self.pocketId = pocketId
        self.note = note
    }

    enum CodingKeys: String, CodingKey {
        case id, name, title, person, amount, total, remaining, paid, direction, type, pocketId, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.name = decodeFlexibleString(c, keys: [.name, .title, .person], defaultValue: "Debt")
        self.amount = decodeFlexibleDouble(c, keys: [.total, .amount], defaultValue: 0)
        let explicitPaid = decodeFlexibleDouble(c, keys: [.paid], defaultValue: -1)
        if explicitPaid >= 0 {
            self.paid = explicitPaid
        } else {
            let rem = decodeFlexibleDouble(c, keys: [.remaining], defaultValue: self.amount)
            self.paid = max(0, self.amount - rem)
        }
        let originalType = decodeFlexibleString(c, keys: [.type, .direction], defaultValue: "owe")
        self.rawType = originalType
        let low = originalType.lowercased()
        if low == "owed" || low == "receivable" {
            self.direction = "owed"
        } else {
            self.direction = "owe"
        }
        self.pocketId = try? c.decode(String.self, forKey: .pocketId)
        self.note = try? c.decode(String.self, forKey: .note)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(amount, forKey: .total)
        try c.encode(amount, forKey: .amount)
        try c.encode(remaining, forKey: .remaining)
        try c.encode(paid, forKey: .paid)
        try c.encodeIfPresent(direction, forKey: .direction)
        let outType = rawType ?? (direction == "owed" ? "receivable" : "owe")
        try c.encode(outType, forKey: .type)
        try c.encodeIfPresent(pocketId, forKey: .pocketId)
        try c.encodeIfPresent(note, forKey: .note)
    }
}

struct KuraLocalState: Codable {
    var lang: String = "th"
    var dark: Bool = true
    var hideDecimals: Bool = false
    var privacy: Bool = false
    var pockets: [KuraPocket] = []
    var txs: [KuraTransaction] = []
    var presets: [KuraPreset] = []
    var goals: [KuraGoal] = []
    var budgets: [KuraBudget] = []
    var bills: [KuraBill] = []
    var shopping: [KuraShoppingItem] = []
    var debts: [KuraDebt] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case lang, dark, hideDecimals, privacy, pockets, txs, presets, goals, budgets, bills, shopping, debts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lang = (try? c.decode(String.self, forKey: .lang)) ?? "th"
        self.dark = (try? c.decode(Bool.self, forKey: .dark)) ?? true
        self.hideDecimals = (try? c.decode(Bool.self, forKey: .hideDecimals)) ?? false
        self.privacy = (try? c.decode(Bool.self, forKey: .privacy)) ?? false
        self.pockets = (try? c.decode([KuraPocket].self, forKey: .pockets)) ?? []
        self.txs = (try? c.decode([KuraTransaction].self, forKey: .txs)) ?? []
        self.presets = (try? c.decode([KuraPreset].self, forKey: .presets)) ?? []
        self.goals = (try? c.decode([KuraGoal].self, forKey: .goals)) ?? []
        self.budgets = (try? c.decode([KuraBudget].self, forKey: .budgets)) ?? []
        self.bills = (try? c.decode([KuraBill].self, forKey: .bills)) ?? []
        self.shopping = (try? c.decode([KuraShoppingItem].self, forKey: .shopping)) ?? []
        self.debts = (try? c.decode([KuraDebt].self, forKey: .debts)) ?? []
    }
}

enum KuraDateHelper {
    static func todayISO() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    static func currentMonthKey() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM"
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
