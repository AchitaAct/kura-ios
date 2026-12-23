import SwiftUI
import Charts

struct GoalsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    @State private var mainTab: Int = 0 // 0 = Goals & Budgets, 1 = Portfolio DCA
    @State private var goalFilter: String = "all" // "all" | "goal" | "budget"
    @State private var budgetDisplayMode: String = "spent" // "spent" | "remaining"
    @State private var portfolioRange: String = "all" // "3m" | "1y" | "all"

    @State private var showAddPocket: Bool = false
    @State private var addPocketRole: String = "goal"
    @State private var editingPocket: KuraPocket? = nil

    @State private var showAddPortfolio: Bool = false
    @State private var editingPortfolio: KuraPortfolioItem? = nil

    private var goalPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.goalTarget ?? 0) > 0 || $0.role == "goal" }
    }

    private var budgetPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.budgetLimit ?? 0) > 0 || $0.role == "budget" }
    }

    private var filteredGoalBudgetPockets: [KuraPocket] {
        switch goalFilter {
        case "goal": return goalPockets
        case "budget": return budgetPockets
        default:
            var seen = Set<String>()
            var res: [KuraPocket] = []
            for p in goalPockets + budgetPockets {
                if !seen.contains(p.id) {
                    seen.insert(p.id)
                    res.append(p)
                }
            }
            return res
        }
    }

    private func monthSpent(forPocketId pid: String) -> Double {
        let mk = KuraDateHelper.currentMonthKey()
        return store.state.txs
            .filter { $0.type == "expense" && $0.pocketId == pid && KuraDateHelper.monthKey(from: $0.date) == mk }
            .reduce(0) { $0 + $1.amount }
    }

    // MARK: - Portfolio Helpers (Option C Pure DCA)

    private var filteredPortfolio: [KuraPortfolioItem] {
        let sorted = store.state.portfolio.sorted { $0.date > $1.date }
        if portfolioRange == "all" { return sorted }
        let months = portfolioRange == "3m" ? -3 : -12
        let cutoffDate = Calendar(identifier: .gregorian).date(byAdding: .month, value: months, to: Date()) ?? Date()
        let cutoffISO = KuraDateHelper.isoString(from: cutoffDate)
        return sorted.filter { $0.date >= cutoffISO }
    }

    private var totalDCACost: Double {
        filteredPortfolio.reduce(0) { $0 + $1.cost }
    }

    private var uniqueAssetsCount: Int {
        Set(filteredPortfolio.map { $0.symbol.uppercased() }).count
    }

    struct CumulativePoint: Identifiable {
        let id: String
        let date: Date
        let cumulative: Double
    }

    private var cumulativePoints: [CumulativePoint] {
        let asc = filteredPortfolio.sorted { $0.date < $1.date }
        var running = 0.0
        return asc.map { item in
            running += item.cost
            return CumulativePoint(id: item.id, date: KuraDateHelper.date(from: item.date), cumulative: running)
        }
    }

    struct AssetSlice: Identifiable {
        let id: String
        let symbol: String
        let amount: Double
        let pct: Double
    }

    private var allocationSlices: [AssetSlice] {
        var map: [String: Double] = [:]
        for item in filteredPortfolio {
            map[item.symbol.uppercased(), default: 0] += item.cost
        }
        let grand = map.values.reduce(0, +)
        guard grand > 0 else { return [] }
        return map.map { sym, amt in
            AssetSlice(id: sym, symbol: sym, amount: amt, pct: (amt / grand) * 100)
        }.sorted { $0.amount > $1.amount }
    }

    var body: some View {
        ZStack(alignment: .top) {
            KuraAmbientBackdrop()

            VStack(spacing: 0) {
                KuraTopHeaderBar(
                    subtitle: store.isThai ? "เป้าหมาย" : "Goals",
                    primaryTitle: store.isThai ? "เพิ่ม" : "Add",
                    primaryIcon: "plus",
                    onPrimaryAction: {
                        if mainTab == 0 {
                            addPocketRole = (goalFilter == "budget") ? "budget" : "goal"
                            showAddPocket = true
                        } else {
                            showAddPortfolio = true
                        }
                    }
                )

                KuraSegmentedPill(
                    selection: $mainTab,
                    items: [
                        (0, store.isThai ? "เป้าหมายและงบ" : "Goals & Budgets", "target"),
                        (1, store.isThai ? "พอร์ตลงทุน" : "Portfolio DCA", "chart.line.uptrend.xyaxis")
                    ]
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        if mainTab == 0 {
                            goalsAndBudgetsSection
                        } else {
                            portfolioSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
            }
        }
        .sheet(isPresented: $showAddPocket) {
            PocketEditorSheet(defaultRole: addPocketRole)
                .environmentObject(store)
        }
        .sheet(item: $editingPocket) { pocket in
            PocketEditorSheet(editing: pocket)
                .environmentObject(store)
        }
        .sheet(isPresented: $showAddPortfolio) {
            PortfolioEditorSheet()
                .environmentObject(store)
        }
        .sheet(item: $editingPortfolio) { item in
            PortfolioEditorSheet(editing: item)
                .environmentObject(store)
        }
    }

    // MARK: - Sub-tab 1: Goals & Budgets

    private var goalsAndBudgetsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Filter chips
            HStack(spacing: 8) {
                filterChip(id: "all", label: store.isThai ? "ทั้งหมด" : "All")
                filterChip(id: "goal", label: store.isThai ? "เป้าหมายออม" : "Goals")
                filterChip(id: "budget", label: store.isThai ? "คุมงบ" : "Budgets")
                Spacer()
            }

            // Budget Display Mode Toggle
            if goalFilter != "goal" && !budgetPockets.isEmpty {
                HStack(spacing: 8) {
                    Text(store.isThai ? "แสดงงบแบบ:" : "Budget view:")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Button {
                        budgetDisplayMode = "spent"
                    } label: {
                        Text(store.isThai ? "ดูยอดที่ใช้ไป" : "Spent")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(budgetDisplayMode == "spent" ? .white : .secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .kuraLiquidCapsule(tint: budgetDisplayMode == "spent" ? store.accentColor : nil, interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        budgetDisplayMode = "remaining"
                    } label: {
                        Text(store.isThai ? "ดูยอดคงเหลือจริง" : "Remaining")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(budgetDisplayMode == "remaining" ? .white : .secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .kuraLiquidCapsule(tint: budgetDisplayMode == "remaining" ? store.accentColor : nil, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }

            if filteredGoalBudgetPockets.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "target")
                        .font(.largeTitle)
                        .foregroundStyle(store.accentColor.opacity(0.7))
                    Text(store.isThai ? "ยังไม่มีกระเป๋าเป้าหมายหรือคุมงบ" : "No goal or budget pockets yet")
                        .font(.subheadline.weight(.semibold))
                    Text(store.isThai ? "กด + เพิ่ม เพื่อตั้งเป้าหมายออมหรือวงเงินคุมงบ" : "Tap + Add to create a savings goal or budget limit")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(28)
                .kuraCardGlass(cornerRadius: 22)
            } else {
                ForEach(filteredGoalBudgetPockets) { pocket in
                    goalOrBudgetCard(pocket)
                }
            }
        }
    }

    private func filterChip(id: String, label: String) -> some View {
        let active = goalFilter == id
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { goalFilter = id }
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(active ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .kuraLiquidCapsule(tint: active ? store.accentColor : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func goalOrBudgetCard(_ pocket: KuraPocket) -> some View {
        let pColor = Color(hex: pocket.color)
        let isGoal = (pocket.goalTarget ?? 0) > 0 || pocket.role == "goal"
        let target = isGoal ? (pocket.goalTarget ?? 0) : (pocket.budgetLimit ?? 0)
        let spentThisMonth = monthSpent(forPocketId: pocket.id)

        let displayPrimary: Double = isGoal
            ? pocket.balance
            : (budgetDisplayMode == "spent" ? spentThisMonth : pocket.balance)

        let ratio: Double = {
            guard target > 0 else { return 0 }
            if isGoal {
                return min(1.0, max(0.0, pocket.balance / target))
            } else if budgetDisplayMode == "spent" {
                return min(1.0, max(0.0, spentThisMonth / target))
            } else {
                return min(1.0, max(0.0, pocket.balance / target))
            }
        }()

        let isGoalReached = isGoal && target > 0 && pocket.balance >= target
        let isOverBudget = !isGoal && target > 0 && spentThisMonth > target

        return Button {
            editingPocket = pocket
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: kuraSFSymbol(for: pocket.icon, pocketName: pocket.name))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(pColor)
                        .frame(width: 36, height: 36)
                        .background(pColor.opacity(0.18), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(pocket.name)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if isGoalReached {
                                Text(store.isThai ? "ถึงเป้าแล้ว!" : "Reached!")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.green, in: Capsule())
                            } else if isOverBudget {
                                Text(store.isThai ? "เกินงบ" : "Over")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.red, in: Capsule())
                            }
                        }
                        Text(isGoal
                             ? (store.isThai ? "เป้าหมายออม" : "Savings Goal")
                             : (budgetDisplayMode == "spent"
                                ? (store.isThai ? "คุมงบ · ใช้ไปแล้วเดือนนี้" : "Budget · Spent this month")
                                : (store.isThai ? "คุมงบ · คงเหลือจริง" : "Budget · Remaining")))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(KuraDateHelper.formatMoney(displayPrimary, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(isOverBudget ? .red : .primary)
                    Text("/ " + KuraDateHelper.formatMoney(target, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(ratio * 100))%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isGoalReached ? .green : (isOverBudget ? .red : pColor))
                }

                ProgressView(value: ratio)
                    .tint(isGoalReached ? .green : (isOverBudget ? .red : pColor))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kuraCardGlass(cornerRadius: 20, tint: pColor.opacity(0.06), borderColor: pColor.opacity(0.35))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sub-tab 2: Portfolio DCA (Option C)

    private var portfolioSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Range selector 3M / 1Y / All
            HStack(spacing: 8) {
                ForEach([("3m", "3M"), ("1y", "1Y"), ("all", "All")], id: \.0) { code, label in
                    let active = portfolioRange == code
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { portfolioRange = code }
                    } label: {
                        Text(label)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(active ? .white : .primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .kuraLiquidCapsule(tint: active ? store.accentColor : nil, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            // Pure DCA KPI Card
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.isThai ? "ยอดลงทุนสะสม (DCA)" : "Total Invested (DCA)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(KuraDateHelper.formatMoney(totalDCACost, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(store.accentColor)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(store.isThai ? "\(filteredPortfolio.count) ไม้" : "\(filteredPortfolio.count) buys")
                        .font(.caption.weight(.bold))
                    Text(store.isThai ? "\(uniqueAssetsCount) สินทรัพย์" : "\(uniqueAssetsCount) assets")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22, tint: store.accentColor.opacity(0.08))

            // Cumulative DCA Chart
            if cumulativePoints.count >= 2 {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.isThai ? "ยอดสะสมตามเวลา" : "Cumulative DCA")
                        .font(.subheadline.weight(.bold))
                    Chart(cumulativePoints) { pt in
                        AreaMark(
                            x: .value("Date", pt.date),
                            y: .value("Total", pt.cumulative)
                        )
                        .foregroundStyle(store.accentColor.opacity(0.22))
                        LineMark(
                            x: .value("Date", pt.date),
                            y: .value("Total", pt.cumulative)
                        )
                        .foregroundStyle(store.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    }
                    .frame(height: 160)
                }
                .padding(16)
                .kuraCardGlass(cornerRadius: 22)
            }

            // Asset Allocation Donut
            if !allocationSlices.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.isThai ? "สัดส่วนสินทรัพย์" : "Asset Allocation")
                        .font(.subheadline.weight(.bold))
                    HStack(spacing: 14) {
                        Chart(allocationSlices) { slice in
                            SectorMark(
                                angle: .value("Cost", slice.amount),
                                innerRadius: .ratio(0.58),
                                angularInset: 2
                            )
                            .cornerRadius(5)
                            .foregroundStyle(by: .value("Symbol", slice.symbol))
                        }
                        .chartLegend(.hidden)
                        .frame(width: 120, height: 120)

                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(allocationSlices.prefix(6)) { slice in
                                HStack {
                                    Text(slice.symbol)
                                        .font(.caption.weight(.bold))
                                    Spacer()
                                    Text(String(format: "%.1f%%", slice.pct))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .padding(16)
                .kuraCardGlass(cornerRadius: 22)
            }

            // DCA Records List with click-anywhere edit + inline pencil/trash
            VStack(alignment: .leading, spacing: 8) {
                Text(store.isThai ? "ประวัติการลงทุน" : "DCA Records")
                    .font(.headline)

                if filteredPortfolio.isEmpty {
                    Text(store.isThai ? "ยังไม่มีรายการลงทุน กด + เพิ่ม เพื่อเริ่มบันทึก" : "No DCA records yet")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .kuraCardGlass(cornerRadius: 20)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(filteredPortfolio.enumerated()), id: \.element.id) { idx, item in
                            HStack(spacing: 10) {
                                Button {
                                    editingPortfolio = item
                                } label: {
                                    HStack(spacing: 10) {
                                        Text(item.symbol)
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(store.accentColor)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 6)
                                            .background(store.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(KuraDateHelper.displayDateHeader(item.date, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra) + ((item.note?.isEmpty == false) ? " · \(item.note!)" : ""))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text(KuraDateHelper.formatMoney(item.cost, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                            .font(.subheadline.weight(.bold))
                                            .monospacedDigit()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    editingPortfolio = item
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 26, height: 26)
                                }
                                .buttonStyle(.plain)

                                Button(role: .destructive) {
                                    store.deletePortfolioItem(id: item.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundStyle(.red.opacity(0.8))
                                        .frame(width: 26, height: 26)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)

                            if idx < filteredPortfolio.count - 1 {
                                Divider().padding(.leading, 56)
                            }
                        }
                    }
                    .kuraCardGlass(cornerRadius: 20)
                }
            }
        }
    }
}

struct PortfolioEditorSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraPortfolioItem? = nil

    @State private var symbol: String = ""
    @State private var name: String = ""
    @State private var costText: String = ""
    @State private var date: Date = Date()
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "สัญลักษณ์ (เช่น VOO, BTC, ทองคำ)" : "Symbol (e.g. VOO, BTC)", text: $symbol)
                TextField(store.isThai ? "ชื่อสินทรัพย์ (ถ้ามี)" : "Asset name (optional)", text: $name)
                TextField(store.isThai ? "ยอดเงินที่ลงทุน" : "Invested amount", text: $costText)
                    .keyboardType(.decimalPad)
                DatePicker(store.isThai ? "วันที่ลงทุน" : "Date", selection: $date, displayedComponents: .date)
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)

                if let editing {
                    Section {
                        Button(role: .destructive) {
                            store.deletePortfolioItem(id: editing.id)
                            dismiss()
                        } label: {
                            Label(store.isThai ? "ลบรายการนี้" : "Delete Record", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มรายการลงทุน DCA" : "Add DCA Entry") : (store.isThai ? "แก้ไขรายการลงทุน" : "Edit DCA Entry"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let c = Double(costText.replacingOccurrences(of: ",", with: "")) ?? 0
                        if c > 0 {
                            if let editing {
                                store.updatePortfolioItem(id: editing.id, symbol: symbol, name: name, date: date, cost: c, currentValue: c, note: note)
                            } else {
                                store.addPortfolioItem(symbol: symbol, name: name, date: date, cost: c, currentValue: c, note: note)
                            }
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(symbol.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (Double(costText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                }
            }
            .onAppear {
                if let editing {
                    symbol = editing.symbol
                    name = editing.name
                    costText = String(format: "%.2f", editing.cost)
                    date = KuraDateHelper.date(from: editing.date)
                    note = editing.note ?? ""
                }
            }
        }
    }
}
