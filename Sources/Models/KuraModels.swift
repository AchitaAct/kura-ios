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
        case .transfer: return isThai ? "ย้ายเงิน" : "Transfer"
        }
    }
}

struct KuraSafeToSpendConfig: Codable, Equatable {
    /// "eom" | "custom" | "payday" | "weekly" | "target_date"
    var mode: String = "eom"
    var customDays: Int = 14
    var payday: Int = 25
    var targetDate: String = ""
    var deductBills: Bool = true
    var reserveAmount: Double = 0
    /// "day" | "week"
    var unit: String = "day"
    /// Empty means all visible non-goal pockets
    var selectedPocketIds: [String] = []
}

struct KuraAccountProfile: Codable, Equatable {
    var displayName: String = ""
    var email: String = ""
    /// "local" | "google" | "email"
    var provider: String = "local"
    var linkedProviders: [String] = []
    var isSignedIn: Bool = false
}

struct KuraCustomTag: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var colorHex: String

    var hashtag: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        return trimmed.hasPrefix("#") ? trimmed : "#" + trimmed
    }
}

struct KuraLocalBackupMeta: Identifiable, Codable, Equatable {
    var id: String
    var timestamp: Date
    var filename: String
    var pocketsCount: Int
    var txsCount: Int
    var totalBalance: Double
    var reason: String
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

    init(id: String, name: String, balance: Double, color: String, icon: String? = nil, role: String? = nil, hidden: Bool? = nil, goalTarget: Double? = nil, budgetLimit: Double? = nil) {
        self.id = id
        self.name = name
        self.balance = balance
        self.color = color
        self.icon = icon
        self.role = role
        self.hidden = hidden
        self.goalTarget = goalTarget
        self.budgetLimit = budgetLimit
    }

    enum CodingKeys: String, CodingKey {
        case id, name, balance, color, icon, role, hidden, goalTarget, budgetLimit
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.name = decodeFlexibleString(c, keys: [.name], defaultValue: "Pocket")
        self.balance = decodeFlexibleDouble(c, keys: [.balance], defaultValue: 0)
        self.color = decodeFlexibleString(c, keys: [.color], defaultValue: "#EA580C")
        self.icon = try? c.decode(String.self, forKey: .icon)
        self.role = try? c.decode(String.self, forKey: .role)
        self.hidden = try? c.decode(Bool.self, forKey: .hidden)
        let gt = decodeFlexibleDouble(c, keys: [.goalTarget], defaultValue: -1)
        self.goalTarget = gt > 0 ? gt : nil
        let bl = decodeFlexibleDouble(c, keys: [.budgetLimit], defaultValue: -1)
        self.budgetLimit = bl > 0 ? bl : nil
    }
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
    var sheetRow: Int?
    var sheetPocket: String?
    var signedAmount: Double?

    init(id: String, date: String, title: String, amount: Double, type: String, pocketId: String, toPocketId: String? = nil, note: String? = nil, time: String? = nil, sheetRow: Int? = nil, sheetPocket: String? = nil, signedAmount: Double? = nil) {
        self.id = id
        self.date = date
        self.title = title
        self.amount = amount
        self.type = type
        self.pocketId = pocketId
        self.toPocketId = toPocketId
        self.note = note
        self.time = time
        self.sheetRow = sheetRow
        self.sheetPocket = sheetPocket
        self.signedAmount = signedAmount
    }

    enum CodingKeys: String, CodingKey {
        case id, date, title, amount, type, pocketId, toPocketId, note, time, sheetRow, sheetPocket, signedAmount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        let rawTxDate = decodeFlexibleString(c, keys: [.date], defaultValue: KuraDateHelper.todayISO())
        let normTxDate = KuraDateHelper.normalizeToISO(rawTxDate)
        self.date = normTxDate.isEmpty ? KuraDateHelper.todayISO() : normTxDate
        self.title = decodeFlexibleString(c, keys: [.title], defaultValue: "")
        self.amount = decodeFlexibleDouble(c, keys: [.amount], defaultValue: 0)
        self.type = decodeFlexibleString(c, keys: [.type], defaultValue: "expense")
        self.pocketId = decodeFlexibleString(c, keys: [.pocketId], defaultValue: "")
        self.toPocketId = try? c.decode(String.self, forKey: .toPocketId)
        self.note = try? c.decode(String.self, forKey: .note)
        self.time = try? c.decode(String.self, forKey: .time)
        let sr = decodeFlexibleInt(c, keys: [.sheetRow], defaultValue: -1)
        self.sheetRow = sr >= 0 ? sr : nil
        self.sheetPocket = try? c.decode(String.self, forKey: .sheetPocket)
        if c.contains(.signedAmount) {
            let sa = decodeFlexibleDouble(c, keys: [.signedAmount], defaultValue: Double.nan)
            self.signedAmount = sa.isNaN ? nil : sa
        } else {
            self.signedAmount = nil
        }
    }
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
    var role: String?
    var spent: Double?
    var limit: Double
    var color: String?
    var pocketId: String?
    var cycle: String?
    var cycleDays: Int?
    var keywords: [String]?
    var displayMode: String?
    var note: String?

    init(
        id: String,
        name: String,
        role: String? = "budget",
        spent: Double? = nil,
        limit: Double,
        color: String? = "#EA580C",
        pocketId: String? = nil,
        cycle: String? = "monthly",
        cycleDays: Int? = nil,
        keywords: [String]? = nil,
        displayMode: String? = "spent",
        note: String? = nil
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.spent = spent
        self.limit = limit
        self.color = color
        self.pocketId = pocketId
        self.cycle = cycle
        self.cycleDays = cycleDays
        self.keywords = keywords
        self.displayMode = displayMode
        self.note = note
    }

    var resolvedCycleDays: Int {
        if let d = cycleDays, d > 0 { return d }
        let low = (cycle ?? "monthly").lowercased()
        if low.contains("week") || low.contains("สัปดาห์") { return 7 }
        if low.contains("year") || low.contains("annual") || low.contains("ปี") { return 365 }
        return 30
    }

    enum CodingKeys: String, CodingKey {
        case id, name, title, role, spent, current, limit, target, amount, color, pocketId, cycle, budgetCycle, period, cycleDays, budgetCycleDays, keywords, keyword, displayMode, mode, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.name = decodeFlexibleString(c, keys: [.name, .title], defaultValue: "Budget")
        self.role = decodeFlexibleString(c, keys: [.role], defaultValue: "budget")
        let sp = decodeFlexibleDouble(c, keys: [.spent, .current], defaultValue: -1)
        self.spent = sp >= 0 ? sp : nil
        self.limit = decodeFlexibleDouble(c, keys: [.limit, .target, .amount], defaultValue: 0)
        self.color = try? c.decode(String.self, forKey: .color)
        self.pocketId = try? c.decode(String.self, forKey: .pocketId)
        self.cycle = decodeFlexibleString(c, keys: [.budgetCycle, .cycle, .period], defaultValue: "monthly")
        let cd = decodeFlexibleInt(c, keys: [.budgetCycleDays, .cycleDays], defaultValue: 0)
        self.cycleDays = cd > 0 ? cd : nil
        if let arr = try? c.decode([String].self, forKey: .keywords) {
            self.keywords = arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        } else if let rawKw = try? c.decode(String.self, forKey: .keywords), !rawKw.isEmpty {
            self.keywords = rawKw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        } else if let rawKw = try? c.decode(String.self, forKey: .keyword), !rawKw.isEmpty {
            self.keywords = rawKw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        } else {
            self.keywords = nil
        }
        self.displayMode = decodeFlexibleString(c, keys: [.displayMode, .mode], defaultValue: "spent")
        self.note = try? c.decode(String.self, forKey: .note)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        let resolvedRole = (role?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? role! : "budget"
        let resolvedCycle = (cycle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? cycle! : "monthly"
        let resolvedMode = (displayMode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? displayMode! : "spent"
        let resolvedColor = (color?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? color! : "#EA580C"
        let kwString = (keywords ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: ", ")

        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(resolvedRole, forKey: .role)
        try c.encode(limit, forKey: .target)
        try c.encode(limit, forKey: .limit)
        try c.encode(spent ?? 0, forKey: .current)
        try c.encode(spent ?? 0, forKey: .spent)
        try c.encode(kwString, forKey: .keywords)
        try c.encode(resolvedCycle, forKey: .budgetCycle)
        try c.encode(resolvedCycle, forKey: .cycle)
        try c.encode(resolvedCycleDays, forKey: .budgetCycleDays)
        try c.encode(resolvedCycleDays, forKey: .cycleDays)
        try c.encode(resolvedMode, forKey: .displayMode)
        try c.encode(resolvedColor, forKey: .color)
        try c.encode(note ?? "", forKey: .note)
        try c.encodeIfPresent(pocketId, forKey: .pocketId)
    }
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

    var isYearly: Bool {
        let low = (cycle ?? "").lowercased()
        if low.contains("year") || low.contains("annual") || low.contains("รายปี") {
            return true
        }
        if let dt = dueText?.lowercased(), !dt.isEmpty {
            let monthHints = ["ม.ค.", "ก.พ.", "มี.ค.", "เม.ย.", "พ.ค.", "มิ.ย.", "ก.ค.", "ส.ค.", "ก.ย.", "ต.ค.", "พ.ย.", "ธ.ค.", "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            if monthHints.contains(where: { dt.contains($0) }) {
                return true
            }
        }
        return false
    }

    var isOtherCycle: Bool {
        let low = (cycle ?? "monthly").lowercased()
        return !isYearly && !low.contains("month") && !low.contains("รายเดือน") && !low.isEmpty
    }

    var cycleGroup: String {
        if isYearly { return "yearly" }
        if isOtherCycle { return "other" }
        return "monthly"
    }

    func cycleDisplayLabel(isThai: Bool) -> String {
        let raw = (cycle ?? "monthly").trimmingCharacters(in: .whitespacesAndNewlines)
        let low = raw.lowercased()
        if isYearly { return isThai ? "รายปี" : "Yearly" }
        if low.isEmpty || low == "monthly" || low.contains("รายเดือน") {
            return isThai ? "รายเดือน" : "Monthly"
        }
        if low == "weekly" || low.contains("สัปดาห์") {
            return low.contains("2") || low == "biweekly"
                ? (isThai ? "ทุก 2 สัปดาห์" : "Biweekly")
                : (isThai ? "รายสัปดาห์" : "Weekly")
        }
        if low == "biweekly" { return isThai ? "ทุก 2 สัปดาห์" : "Biweekly" }
        if low == "quarterly" || low.contains("ไตรมาส") || low.contains("3 เดือน") {
            return isThai ? "รายไตรมาส" : "Quarterly"
        }
        if low == "semiannual" || low.contains("6 เดือน") {
            return isThai ? "ราย 6 เดือน" : "Semi-Annual"
        }
        if low == "other" || low == "custom" {
            return isThai ? "รอบอื่นๆ" : "Other"
        }
        return raw
    }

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
        case id, name, title, amount, price, day, dueDay, dueDate, dueText, cycle, type, pocketId, lastPaidMonth, paid, color, note, detail, statusNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.name = decodeFlexibleString(c, keys: [.name, .title], defaultValue: "Bill")
        self.amount = decodeFlexibleDouble(c, keys: [.amount, .price], defaultValue: 0)
        self.dueDay = min(31, max(1, decodeFlexibleInt(c, keys: [.dueDay, .day, .dueDate, .dueText], defaultValue: 1)))
        self.dueText = try? c.decode(String.self, forKey: .dueText)
        self.cycle = decodeFlexibleString(c, keys: [.cycle, .type], defaultValue: "monthly")
        let rawPid = (try? c.decode(String.self, forKey: .pocketId))?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.pocketId = (rawPid?.isEmpty == false) ? rawPid : nil
        if let lpm = try? c.decode(String.self, forKey: .lastPaidMonth), !lpm.isEmpty {
            self.lastPaidMonth = lpm
        } else if let paidBool = try? c.decode(Bool.self, forKey: .paid), paidBool {
            self.lastPaidMonth = KuraDateHelper.currentMonthKey()
        } else {
            self.lastPaidMonth = nil
        }
        self.color = try? c.decode(String.self, forKey: .color)
        let rawNote = (try? c.decode(String.self, forKey: .note))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawDetail = (try? c.decode(String.self, forKey: .detail))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawStatus = (try? c.decode(String.self, forKey: .statusNote))?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let n = rawNote, !n.isEmpty {
            self.note = n
        } else {
            let combined = [rawDetail, rawStatus].compactMap { ($0?.isEmpty == false) ? $0 : nil }.joined(separator: " · ")
            self.note = combined.isEmpty ? nil : combined
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(amount, forKey: .amount)
        try c.encode(dueDay, forKey: .day)
        try c.encode(dueDay, forKey: .dueDay)
        try c.encodeIfPresent(dueText, forKey: .dueText)
        try c.encodeIfPresent(cycle, forKey: .cycle)
        try c.encode(pocketId ?? "", forKey: .pocketId)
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
        case id, name, title, amount, price, pocketId, bought, done, purchased, owned, note, spec, category, phase, priority, timeline, when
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
        self.timeline = (try? c.decode(String.self, forKey: .timeline)) ?? (try? c.decode(String.self, forKey: .when))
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

struct KuraPurchaseHistory: Identifiable, Codable, Hashable {
    var id: String
    var date: String
    var name: String
    var price: Double
    var sellPrice: Double?
    var category: String?
    var note: String?
    var paymentStatus: String?
    var deliveryStatus: String?

    init(id: String, date: String, name: String, price: Double, sellPrice: Double? = nil, category: String? = nil, note: String? = nil, paymentStatus: String? = nil, deliveryStatus: String? = nil) {
        self.id = id
        self.date = date
        self.name = name
        self.price = price
        self.sellPrice = sellPrice
        self.category = category
        self.note = note
        self.paymentStatus = paymentStatus
        self.deliveryStatus = deliveryStatus
    }

    enum CodingKeys: String, CodingKey {
        case id, date, name, title, price, amount, sellPrice, soldPrice, sell, category, note, paymentStatus, deliveryStatus
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.date = KuraDateHelper.normalizeToISO(decodeFlexibleString(c, keys: [.date], defaultValue: ""))
        self.name = decodeFlexibleString(c, keys: [.name, .title], defaultValue: "Item")
        self.price = decodeFlexibleDouble(c, keys: [.price, .amount], defaultValue: 0)
        let sp = decodeFlexibleDouble(c, keys: [.sellPrice, .soldPrice, .sell], defaultValue: -1)
        self.sellPrice = sp > 0 ? sp : nil
        self.category = try? c.decode(String.self, forKey: .category)
        self.note = try? c.decode(String.self, forKey: .note)
        self.paymentStatus = try? c.decode(String.self, forKey: .paymentStatus)
        self.deliveryStatus = try? c.decode(String.self, forKey: .deliveryStatus)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(date, forKey: .date)
        try c.encode(name, forKey: .name)
        try c.encode(price, forKey: .price)
        if let sp = sellPrice, sp > 0 {
            try c.encode(sp, forKey: .sellPrice)
        }
        try c.encodeIfPresent(category, forKey: .category)
        // Code.gs reads column E from `note`; mirror status into `note` when `note` is empty so Sheet preserves status.
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedNote.isEmpty {
            try c.encode(trimmedNote, forKey: .note)
        } else {
            let statusParts = [paymentStatus, deliveryStatus].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !statusParts.isEmpty {
                try c.encode(statusParts.joined(separator: " · "), forKey: .note)
            }
        }
        try c.encodeIfPresent(paymentStatus, forKey: .paymentStatus)
        try c.encodeIfPresent(deliveryStatus, forKey: .deliveryStatus)
    }
}

struct KuraPortfolioItem: Identifiable, Codable, Hashable {
    var id: String
    var symbol: String
    var name: String
    var date: String
    var cost: Double
    var currentValue: Double
    var note: String?

    init(id: String, symbol: String, name: String = "", date: String, cost: Double, currentValue: Double? = nil, note: String? = nil) {
        self.id = id
        self.symbol = symbol
        self.name = name.isEmpty ? symbol : name
        self.date = date
        self.cost = cost
        self.currentValue = currentValue ?? cost
        self.note = note
    }

    enum CodingKeys: String, CodingKey {
        case id, symbol, asset, ticker, name, date, amount, cost, currentValue, value, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        let sym = decodeFlexibleString(c, keys: [.symbol, .asset, .ticker, .name], defaultValue: "DCA")
        self.symbol = sym
        self.name = decodeFlexibleString(c, keys: [.name, .symbol, .asset], defaultValue: sym)
        self.date = KuraDateHelper.normalizeToISO(decodeFlexibleString(c, keys: [.date], defaultValue: ""))
        let cVal = decodeFlexibleDouble(c, keys: [.cost, .amount], defaultValue: 0)
        self.cost = cVal
        let cur = decodeFlexibleDouble(c, keys: [.currentValue, .value], defaultValue: -1)
        self.currentValue = cur >= 0 ? cur : cVal
        self.note = try? c.decode(String.self, forKey: .note)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(symbol, forKey: .symbol)
        try c.encode(name, forKey: .name)
        try c.encode(date, forKey: .date)
        try c.encode(cost, forKey: .cost)
        try c.encode(cost, forKey: .amount)
        try c.encode(currentValue, forKey: .currentValue)
        try c.encodeIfPresent(note, forKey: .note)
    }
}

struct KuraSplitRule: Identifiable, Codable, Hashable {
    var id: String
    var pocketId: String
    var mode: String // "percent" | "fixed"
    var value: Double

    init(id: String = "sr_" + UUID().uuidString.prefix(8), pocketId: String, mode: String = "percent", value: Double) {
        self.id = id
        self.pocketId = pocketId
        self.mode = mode
        self.value = value
    }

    enum CodingKeys: String, CodingKey {
        case id, pocketId, mode, type, value, amount, pct, percent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: UUID().uuidString)
        self.pocketId = decodeFlexibleString(c, keys: [.pocketId], defaultValue: "")
        let rawMode = decodeFlexibleString(c, keys: [.mode, .type], defaultValue: "percent").lowercased()
        self.mode = (rawMode == "fixed" || rawMode == "amount") ? "fixed" : "percent"
        self.value = decodeFlexibleDouble(c, keys: [.value, .pct, .percent, .amount], defaultValue: 0)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(pocketId, forKey: .pocketId)
        try c.encode(mode, forKey: .mode)
        try c.encode(value, forKey: .value)
    }
}

struct KuraDebtPayment: Identifiable, Codable, Hashable {
    var id: String
    var date: String
    var amount: Double
    var kind: String? // "pay" | "add"
    var pocketId: String?
    var note: String?

    init(id: String = "dp_" + UUID().uuidString.prefix(8), date: String, amount: Double, kind: String? = "pay", pocketId: String? = nil, note: String? = nil) {
        self.id = id
        self.date = date
        self.amount = amount
        self.kind = kind
        self.pocketId = pocketId
        self.note = note
    }

    enum CodingKeys: String, CodingKey {
        case id, date, amount, kind, type, pocketId, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = decodeFlexibleString(c, keys: [.id], defaultValue: "dp_" + UUID().uuidString.prefix(8))
        self.date = decodeFlexibleString(c, keys: [.date], defaultValue: KuraDateHelper.todayISO())
        self.amount = decodeFlexibleDouble(c, keys: [.amount], defaultValue: 0)
        self.kind = (try? c.decode(String.self, forKey: .kind)) ?? (try? c.decode(String.self, forKey: .type)) ?? "pay"
        self.pocketId = try? c.decode(String.self, forKey: .pocketId)
        self.note = try? c.decode(String.self, forKey: .note)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(date, forKey: .date)
        try c.encode(amount, forKey: .amount)
        try c.encodeIfPresent(kind, forKey: .kind)
        try c.encodeIfPresent(pocketId, forKey: .pocketId)
        try c.encodeIfPresent(note, forKey: .note)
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
    var dueDate: String?
    var note: String?
    var history: [KuraDebtPayment]?

    var remaining: Double {
        max(0, amount - paid)
    }

    var isSettled: Bool {
        remaining <= 0.009
    }

    var isInstallment: Bool {
        let low = (rawType ?? "").lowercased()
        return low.contains("install") || low.contains("ผ่อน") || (note ?? "").lowercased().contains("ผ่อน")
    }

    init(id: String, name: String, amount: Double, paid: Double = 0, direction: String? = "owe", rawType: String? = nil, pocketId: String? = nil, dueDate: String? = nil, note: String? = nil, history: [KuraDebtPayment]? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.paid = paid
        self.direction = direction
        self.rawType = rawType
        self.pocketId = pocketId
        self.dueDate = dueDate
        self.note = note
        self.history = history
    }

    enum CodingKeys: String, CodingKey {
        case id, name, title, person, amount, total, remaining, paid, direction, type, pocketId, dueDate, note, history, payments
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
        let low = originalType.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        // In Kura Google Sheet / GAS: "owed" / "owe" / "payable" / "debt" = หนี้ที่เราค้าง,
        // while "receivable" / "lend" / "lent" / "owed_to_me" / "คนอื่นติดเรา" = คนอื่นติดเรา.
        if low == "receivable" || low == "lend" || low == "lent" || low == "owed_to_me" || low.contains("รับคืน") || low.contains("คนอื่นติด") {
            self.direction = "receivable"
        } else {
            self.direction = "owe"
        }
        self.pocketId = try? c.decode(String.self, forKey: .pocketId)
        self.dueDate = try? c.decode(String.self, forKey: .dueDate)
        self.note = try? c.decode(String.self, forKey: .note)
        self.history = (try? c.decode([KuraDebtPayment].self, forKey: .history)) ?? (try? c.decode([KuraDebtPayment].self, forKey: .payments))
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
        let outType = rawType ?? (direction == "receivable" ? "receivable" : "owed")
        try c.encode(outType, forKey: .type)
        try c.encodeIfPresent(pocketId, forKey: .pocketId)
        try c.encodeIfPresent(dueDate, forKey: .dueDate)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(history, forKey: .history)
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
    var purchaseHistory: [KuraPurchaseHistory] = []
    var portfolio: [KuraPortfolioItem] = []
    var splitRules: [KuraSplitRule] = []
    var debts: [KuraDebt] = []
    var customTags: [KuraCustomTag] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case lang, dark, hideDecimals, privacy, pockets, txs, presets, goals, budgets, budgetItems, standalonePlans, bills, shopping, purchaseHistory, portfolio, dcas, splitRules, debts, customTags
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
        let sp = (try? c.decode([KuraBudget].self, forKey: .standalonePlans)) ?? []
        let b1 = (try? c.decode([KuraBudget].self, forKey: .budgets)) ?? []
        let b2 = (try? c.decode([KuraBudget].self, forKey: .budgetItems)) ?? []
        var mergedBudgets: [KuraBudget] = []
        var seenBudgetIds = Set<String>()
        for item in sp + b1 + b2 {
            if !seenBudgetIds.contains(item.id) {
                seenBudgetIds.insert(item.id)
                mergedBudgets.append(item)
            }
        }
        self.budgets = mergedBudgets
        self.bills = (try? c.decode([KuraBill].self, forKey: .bills)) ?? []
        self.shopping = (try? c.decode([KuraShoppingItem].self, forKey: .shopping)) ?? []
        self.purchaseHistory = (try? c.decode([KuraPurchaseHistory].self, forKey: .purchaseHistory)) ?? []
        let pf = (try? c.decode([KuraPortfolioItem].self, forKey: .portfolio)) ?? []
        let dc = (try? c.decode([KuraPortfolioItem].self, forKey: .dcas)) ?? []
        self.portfolio = !pf.isEmpty ? pf : dc
        self.splitRules = (try? c.decode([KuraSplitRule].self, forKey: .splitRules)) ?? []
        self.debts = (try? c.decode([KuraDebt].self, forKey: .debts)) ?? []
        self.customTags = (try? c.decode([KuraCustomTag].self, forKey: .customTags)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(lang, forKey: .lang)
        try c.encode(dark, forKey: .dark)
        try c.encode(hideDecimals, forKey: .hideDecimals)
        try c.encode(privacy, forKey: .privacy)
        try c.encode(pockets, forKey: .pockets)
        try c.encode(txs, forKey: .txs)
        try c.encode(presets, forKey: .presets)
        try c.encode(goals, forKey: .goals)
        try c.encode(budgets, forKey: .standalonePlans)
        try c.encode(budgets, forKey: .budgets)
        try c.encode(bills, forKey: .bills)
        try c.encode(shopping, forKey: .shopping)
        try c.encode(purchaseHistory, forKey: .purchaseHistory)
        try c.encode(portfolio, forKey: .portfolio)
        try c.encode(splitRules, forKey: .splitRules)
        try c.encode(debts, forKey: .debts)
        try c.encode(customTags, forKey: .customTags)
    }
}

enum KuraDateHelper {
    private static let gregorian = Calendar(identifier: .gregorian)
    private static let buddhist = Calendar(identifier: .buddhist)
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static let isoDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = posixLocale
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let isoMonthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = posixLocale
        f.dateFormat = "yyyy-MM"
        return f
    }()

    private static let isoTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = posixLocale
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let displayDayTHBE: DateFormatter = {
        let f = DateFormatter()
        f.calendar = buddhist
        f.locale = Locale(identifier: "th_TH")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    private static let displayDayTHCE: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "th_TH")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    private static let displayDayEN: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    private static let displayMonthTHBE: DateFormatter = {
        let f = DateFormatter()
        f.calendar = buddhist
        f.locale = Locale(identifier: "th_TH")
        f.dateFormat = "MMM yyyy"
        return f
    }()

    private static let displayMonthTHCE: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "th_TH")
        f.dateFormat = "MMM yyyy"
        return f
    }()

    private static let displayMonthEN: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "MMM yyyy"
        return f
    }()

    private static let shortMonthTH: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "th_TH")
        f.dateFormat = "MMM"
        return f
    }()

    private static let shortMonthEN: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "MMM"
        return f
    }()

    private static let dayNumFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = posixLocale
        f.dateFormat = "d"
        return f
    }()

    private static let weekdayShortTH: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "th_TH")
        f.dateFormat = "EEE"
        return f
    }()

    private static let weekdayShortEN: DateFormatter = {
        let f = DateFormatter()
        f.calendar = gregorian
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "EEE"
        return f
    }()

    static func dayNumberString(from date: Date) -> String {
        dayNumFormatter.string(from: date)
    }

    static func weekdayShortLabel(from date: Date, isThai: Bool) -> String {
        (isThai ? weekdayShortTH : weekdayShortEN).string(from: date)
    }

    static func currentTimeHHmm(from date: Date = Date()) -> String {
        isoTimeFormatter.string(from: date)
    }

    static func todayISO() -> String {
        isoString(from: Date())
    }

    static func currentMonthKey() -> String {
        isoMonthFormatter.string(from: Date())
    }

    static func isoString(from date: Date) -> String {
        isoDayFormatter.string(from: date)
    }

    private static let iso8601FracFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let iso8601BasicFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let englishDateFormatters: [DateFormatter] = {
        let patterns = [
            "d MMM yyyy", "dd MMM yyyy", "MMM d, yyyy", "MMMM d, yyyy",
            "d MMMM yyyy", "EEE MMM dd yyyy", "yyyy/MM/dd", "dd/MM/yyyy", "d/M/yyyy"
        ]
        return patterns.map { pat in
            let f = DateFormatter()
            f.calendar = gregorian
            f.locale = posixLocale
            f.dateFormat = pat
            return f
        }
    }()

    private static let thaiMonthLookup: [(String, Int)] = [
        ("มกราคม", 1), ("ม.ค.", 1), ("มค", 1),
        ("กุมภาพันธ์", 2), ("ก.พ.", 2), ("กพ", 2),
        ("มีนาคม", 3), ("มี.ค.", 3), ("มีค", 3),
        ("เมษายน", 4), ("เม.ย.", 4), ("เมย", 4),
        ("พฤษภาคม", 5), ("พ.ค.", 5), ("พค", 5),
        ("มิถุนายน", 6), ("มิ.ย.", 6), ("มิย", 6),
        ("กรกฎาคม", 7), ("ก.ค.", 7), ("กค", 7),
        ("สิงหาคม", 8), ("ส.ค.", 8), ("สค", 8),
        ("กันยายน", 9), ("ก.ย.", 9), ("กย", 9),
        ("ตุลาคม", 10), ("ต.ค.", 10), ("ตค", 10),
        ("พฤศจิกายน", 11), ("พ.ย.", 11), ("พย", 11),
        ("ธันวาคม", 12), ("ธ.ค.", 12), ("ธค", 12)
    ]

    private static func isDatePlaceholder(_ raw: String) -> Bool {
        let low = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if low.isEmpty { return true }
        return low == "-" || low == "–" || low == "—" || low == "n/a" || low == "none"
            || low == "null" || low == "ไม่ระบุ" || low == "ไม่ระบุวันที่" || low == "no date"
    }

    private static func normalizeYearToCE(_ rawYear: Int) -> Int {
        if rawYear >= 2400 { return rawYear - 543 }
        if rawYear >= 100 { return rawYear }
        // 2-digit year: 50...99 => Thai BE 2550...2599 -> CE (e.g. 68 -> 2025, 69 -> 2026); 00...49 => CE 2000...2049
        return rawYear >= 50 ? (2500 + rawYear - 543) : (2000 + rawYear)
    }

    private static func makeLocalDay(year: Int, month: Int, day: Int) -> Date? {
        let y = normalizeYearToCE(year)
        guard (1970...2150).contains(y), (1...12).contains(month), (1...31).contains(day) else { return nil }
        var comps = DateComponents()
        comps.calendar = gregorian
        comps.timeZone = TimeZone.current
        comps.year = y
        comps.month = month
        comps.day = day
        comps.hour = 12
        guard let d = gregorian.date(from: comps) else { return nil }
        // Reject overflow dates like Feb 31
        let check = gregorian.dateComponents([.year, .month, .day], from: d)
        guard check.year == y && check.month == month && check.day == day else { return nil }
        return d
    }

    static func date(from iso: String) -> Date {
        parsedDate(from: iso) ?? Date()
    }

    /// Flexibly parses ISO-8601 (including UTC timestamps without 1-day shift), YYYY-M-D, D/M/YYYY,
    /// Buddhist Era years (25xx or 2-digit 68/69), Thai/English month text, YYYY-MM, and Google Sheets serial numbers.
    static func parsedDate(from raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isDatePlaceholder(trimmed) else { return nil }

        // 1. Full ISO-8601 timestamp with timezone / Z (e.g. "2026-12-19T17:00:00.000Z" -> local 2026-12-20 in Bangkok!)
        if trimmed.contains("T") && (trimmed.hasSuffix("Z") || trimmed.contains("+") || trimmed.count > 19) {
            if let instant = iso8601FracFormatter.date(from: trimmed) ?? iso8601BasicFormatter.date(from: trimmed) {
                let c = gregorian.dateComponents(in: TimeZone.current, from: instant)
                if let y = c.year, let m = c.month, let d = c.day {
                    return makeLocalDay(year: y, month: m, day: d)
                }
            }
        }

        // 2. Numeric date separated by '-', '/', or '.' (YYYY-M-D, YYYY/M/D, D/M/YYYY, D/M/YY, YYYY-MM)
        let dateToken = trimmed.split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? trimmed
        let sepParts = dateToken.split(whereSeparator: { $0 == "-" || $0 == "/" || $0 == "." }).map(String.init)
        if sepParts.count == 3,
           let p0 = Int(sepParts[0]), let p1 = Int(sepParts[1]), let p2 = Int(sepParts[2]) {
            if sepParts[0].count == 4 || p0 >= 1900 {
                // YYYY-M-D (supports BE 2569-12-20 -> 2026-12-20)
                if let d = makeLocalDay(year: p0, month: p1, day: p2) { return d }
            } else {
                // D/M/YYYY or D/M/YY (Thai standard day-first; fallback M/D/YYYY if p1 > 12)
                if p1 <= 12, let d = makeLocalDay(year: p2, month: p1, day: p0) { return d }
                if p0 <= 12, let d = makeLocalDay(year: p2, month: p0, day: p1) { return d }
            }
        } else if sepParts.count == 2,
                  let p0 = Int(sepParts[0]), let p1 = Int(sepParts[1]) {
            if sepParts[0].count == 4 || p0 >= 1900 {
                if let d = makeLocalDay(year: p0, month: p1, day: 1) { return d }
            } else if sepParts[1].count == 4 || p1 >= 50 {
                if let d = makeLocalDay(year: p1, month: p0, day: 1) { return d }
            }
        }

        // 3. Google Sheets / Excel serial date number (e.g. 46376 -> 2026-12-20)
        if let serial = Double(trimmed), serial >= 30000 && serial <= 75000 {
            if let epoch = makeLocalDay(year: 1899, month: 12, day: 30) {
                return gregorian.date(byAdding: .day, value: Int(floor(serial)), to: epoch)
            }
        }

        // 4. Thai month text (e.g. "20 ธ.ค. 2569", "20 ธ.ค. 69", "ธ.ค. 68", "9 พฤศจิกายน 2026")
        for (token, monthNum) in thaiMonthLookup {
            if let range = trimmed.range(of: token) {
                let beforeNums = trimmed[..<range.lowerBound]
                    .split(whereSeparator: { !$0.isNumber })
                    .compactMap { Int($0) }
                let afterNums = trimmed[range.upperBound...]
                    .split(whereSeparator: { !$0.isNumber })
                    .compactMap { Int($0) }
                if let rawYear = afterNums.first {
                    let day = beforeNums.last ?? 1
                    if let d = makeLocalDay(year: rawYear, month: monthNum, day: day) {
                        return d
                    }
                }
            }
        }

        // 5. English text dates (e.g. "20 Dec 2026", "Dec 20, 2026", "Mon Dec 20 2026 ...")
        let engPrefix = trimmed.count > 15 ? String(trimmed.prefix(15)) : trimmed
        for f in englishDateFormatters {
            if let d = f.date(from: trimmed) ?? f.date(from: engPrefix) {
                let c = gregorian.dateComponents([.year, .month, .day], from: d)
                if let y = c.year, let m = c.month, let day = c.day {
                    return makeLocalDay(year: y, month: m, day: day)
                }
            }
        }

        return nil
    }

    static func normalizeToISO(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isDatePlaceholder(trimmed) else { return "" }
        if let d = parsedDate(from: trimmed) {
            return isoString(from: d)
        }
        return trimmed
    }

    static func displayDateHeader(_ iso: String, isThai: Bool, useBuddhistEra: Bool = true) -> String {
        let trimmed = iso.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isDatePlaceholder(trimmed) else {
            return isThai ? "ไม่ระบุวันที่" : "No date"
        }
        guard let d = parsedDate(from: trimmed) else { return trimmed }
        if isThai {
            return (useBuddhistEra ? displayDayTHBE : displayDayTHCE).string(from: d)
        }
        return displayDayEN.string(from: d)
    }

    static func monthKey(from iso: String) -> String {
        String(iso.prefix(7))
    }

    static func monthKey(offsetBy deltaMonths: Int, from baseKey: String? = nil) -> String {
        let baseDate = baseKey.flatMap { isoMonthFormatter.date(from: $0) } ?? Date()
        let shifted = gregorian.date(byAdding: .month, value: deltaMonths, to: baseDate) ?? baseDate
        return isoMonthFormatter.string(from: shifted)
    }

    static func monthDisplay(_ monthKey: String, isThai: Bool, useBuddhistEra: Bool = true) -> String {
        guard let date = isoMonthFormatter.date(from: monthKey) else { return monthKey }
        if isThai {
            return (useBuddhistEra ? displayMonthTHBE : displayMonthTHCE).string(from: date)
        }
        return displayMonthEN.string(from: date)
    }

    static func shortMonthLabel(_ monthKey: String, isThai: Bool) -> String {
        guard let date = isoMonthFormatter.date(from: monthKey) else { return monthKey }
        return (isThai ? shortMonthTH : shortMonthEN).string(from: date)
    }

    static func recentMonthKeys(count: Int) -> [String] {
        guard count > 0 else { return [] }
        let cur = currentMonthKey()
        return (0..<count).reversed().map { idx in
            monthKey(offsetBy: -idx, from: cur)
        }
    }

    static func daysRemainingInMonth(from date: Date = Date()) -> Int {
        guard let range = gregorian.range(of: .day, in: .month, for: date) else { return 1 }
        let currentDay = gregorian.component(.day, from: date)
        return max(1, range.count - currentDay + 1)
    }

    /// Remaining days in the current Mon–Sun week, inclusive of today (Mon=7 ... Sat=2, Sun=1).
    static func daysRemainingInWeek(from date: Date = Date()) -> Int {
        let weekday = gregorian.component(.weekday, from: date) // 1 = Sun, 2 = Mon ... 7 = Sat
        if weekday == 1 { return 1 }
        return max(1, 9 - weekday)
    }

    static func daysUntilPayday(_ payday: Int, from date: Date = Date()) -> Int {
        let requestedPayday = min(31, max(1, payday))
        guard let curRange = gregorian.range(of: .day, in: .month, for: date) else { return 1 }
        let currentDay = gregorian.component(.day, from: date)
        let effectiveCurPayday = min(requestedPayday, curRange.count)
        if effectiveCurPayday >= currentDay {
            return max(1, effectiveCurPayday - currentDay + 1)
        }
        let nextMonthDate = gregorian.date(byAdding: .month, value: 1, to: date) ?? date
        let nextMonthDays = gregorian.range(of: .day, in: .month, for: nextMonthDate)?.count ?? 30
        let effectiveNextPayday = min(requestedPayday, nextMonthDays)
        return max(1, (curRange.count - currentDay) + effectiveNextPayday + 1)
    }

    static func daysUntilTargetISO(_ iso: String, from date: Date = Date()) -> Int {
        guard !iso.isEmpty else { return daysRemainingInMonth(from: date) }
        let target = Self.date(from: iso)
        let startOfToday = gregorian.startOfDay(for: date)
        let startOfTarget = gregorian.startOfDay(for: target)
        let comps = gregorian.dateComponents([.day], from: startOfToday, to: startOfTarget)
        return max(1, (comps.day ?? 0) + 1)
    }

    static func formatTime(_ rawTime: String?, use24Hour: Bool) -> String? {
        guard let raw = rawTime?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if use24Hour { return raw }
        let parts = raw.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return raw }
        let suffix = h >= 12 ? "PM" : "AM"
        let h12 = h % 12 == 0 ? 12 : h % 12
        return String(format: "%d:%02d %@", h12, m, suffix)
    }

    private static let moneyFmt0: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 0
        return f
    }()

    private static let moneyFmt2: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()

    static func formatMoney(_ value: Double, hideDecimals: Bool, masked: Bool) -> String {
        if masked { return "••••••" }
        let f = hideDecimals ? moneyFmt0 : moneyFmt2
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}
