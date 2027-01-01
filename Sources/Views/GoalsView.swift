import SwiftUI
import Charts

struct GoalsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var popToTopTrigger: Int = 0

    @State private var mainTab: Int = 0 // 0 = Goals & Budgets, 1 = Portfolio DCA
    @State private var goalFilter: String = "all" // "all" | "goal" | "budget"
    @State private var budgetDisplayModeOverride: String? = nil // nil = per-plan | "spent" | "remaining"
    @State private var portfolioRange: String = "all" // "3m" | "1y" | "all"

    @State private var showAddUnified: Bool = false
    @State private var editingPocket: KuraPocket? = nil
    @State private var editingBudget: KuraBudget? = nil

    @State private var showAddPortfolio: Bool = false
    @State private var editingPortfolio: KuraPortfolioItem? = nil
    @State private var pendingDeletePortfolio: KuraPortfolioItem? = nil
    @State private var pendingDeleteBudget: KuraBudget? = nil

    private var goalPockets: [KuraPocket] {
        store.visiblePockets.filter { ($0.goalTarget ?? 0) > 0 || $0.role == "goal" }
    }

    private var budgetPockets: [KuraPocket] {
        store.visiblePockets.filter { ($0.budgetLimit ?? 0) > 0 || $0.role == "budget" }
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
        let sorted = store.state.portfolio.enumerated().sorted { a, b in
            let da = KuraDateHelper.parsedDate(from: a.element.date)
            let db = KuraDateHelper.parsedDate(from: b.element.date)
            switch (da, db) {
            case let (d1?, d2?):
                if d1 != d2 { return d1 > d2 }
                return a.offset < b.offset
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return a.offset < b.offset
            }
        }.map { $0.element }
        if portfolioRange == "all" { return sorted }
        let months = portfolioRange == "3m" ? -3 : -12
        let cutoffDate = Calendar(identifier: .gregorian).date(byAdding: .month, value: months, to: Date()) ?? Date()
        return sorted.filter { item in
            guard let d = KuraDateHelper.parsedDate(from: item.date) else { return false }
            return d >= cutoffDate
        }
    }

    private var totalDCACost: Double {
        filteredPortfolio.reduce(0) { $0 + $1.cost }
    }

    private var totalPortfolioCurrentValue: Double {
        filteredPortfolio.reduce(0) { $0 + $1.currentValue }
    }

    private var totalPortfolioPnL: Double {
        totalPortfolioCurrentValue - totalDCACost
    }

    private var totalPortfolioPnLPct: Double {
        totalDCACost > 0 ? (totalPortfolioPnL / totalDCACost) * 100.0 : 0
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
        var byDay: [String: Double] = [:]
        for item in filteredPortfolio {
            guard let dt = KuraDateHelper.parsedDate(from: item.date) else { continue }
            let d = KuraDateHelper.isoString(from: dt)
            byDay[d, default: 0] += item.cost
        }
        let sortedDays = byDay.keys.sorted()
        var running = 0.0
        return sortedDays.compactMap { dayISO in
            guard let dt = KuraDateHelper.parsedDate(from: dayISO) else { return nil }
            running += byDay[dayISO] ?? 0
            return CumulativePoint(id: dayISO, date: dt, cumulative: running)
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
                            showAddUnified = true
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

                ScrollViewReader { proxy in
                    List {
                        Color.clear
                            .frame(height: 0)
                            .id("goalsTop")
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        if mainTab == 0 {
                            goalsAndBudgetsSection
                        } else {
                            portfolioSection
                        }
                        Color.clear
                            .frame(height: 92)
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .refreshable {
                        await store.pullFromGoogleSheet()
                    }
                    .onChange(of: popToTopTrigger) { _, _ in
                        withAnimation(.snappy) {
                            proxy.scrollTo("goalsTop", anchor: .top)
                        }
                    }
                    .clipped()
                }
            }
        }
        .sheet(isPresented: $showAddUnified) {
            UnifiedGoalBudgetEditorSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingPocket) { pocket in
            PocketEditorSheet(editing: pocket)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingBudget) { budget in
            UnifiedGoalBudgetEditorSheet(editingBudget: budget)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAddPortfolio) {
            PortfolioEditorSheet()
                .environmentObject(store)
        }
        .alert(
            store.isThai ? "ยืนยันลบรายการลงทุน?" : "Delete Investment?",
            isPresented: Binding(get: { pendingDeletePortfolio != nil }, set: { if !$0 { pendingDeletePortfolio = nil } })
        ) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeletePortfolio = nil }
            Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                if let p = pendingDeletePortfolio { store.deletePortfolioItem(id: p.id) }
                pendingDeletePortfolio = nil
            }
        } message: {
            if let p = pendingDeletePortfolio {
                Text(store.isThai ? "ต้องการลบ \(p.symbol) ยอด \(KuraDateHelper.formatMoney(p.cost, hideDecimals: store.state.hideDecimals, masked: false)) ใช่หรือไม่?" : "Delete \(p.symbol)?")
            }
        }
        .sheet(item: $editingPortfolio) { item in
            PortfolioEditorSheet(editing: item)
                .environmentObject(store)
        }
    }

    // MARK: - Sub-tab 1: Goals & Budgets

    @ViewBuilder
    private var goalsAndBudgetsSection: some View {
        let standaloneBudgets: [KuraBudget] = store.state.budgets.filter { b in
            let isStandaloneGoal = (b.role ?? "budget").lowercased() == "goal"
            if goalFilter == "goal" { return isStandaloneGoal }
            if goalFilter == "budget" { return !isStandaloneGoal }
            return true
        }
        VStack(alignment: .leading, spacing: 12) {
            // Filter chips
            HStack(spacing: 8) {
                filterChip(id: "all", label: store.isThai ? "ทั้งหมด" : "All")
                filterChip(id: "goal", label: store.isThai ? "เป้าหมายออม" : "Goals")
                filterChip(id: "budget", label: store.isThai ? "คุมงบ" : "Budgets")
                Spacer()
            }

            // Budget Display Mode Toggle
            if goalFilter != "goal" && (!budgetPockets.isEmpty || !standaloneBudgets.isEmpty) {
                HStack(spacing: 8) {
                    Text(store.isThai ? "แสดงงบแบบ:" : "Budget view:")
                        .font(store.appFont(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Button {
                        budgetDisplayModeOverride = (budgetDisplayModeOverride == "spent") ? nil : "spent"
                    } label: {
                        Text(store.isThai ? "ดูยอดที่ใช้ไป" : "Spent")
                            .font(store.appFont(size: 11, weight: .semibold))
                            .foregroundStyle(budgetDisplayModeOverride == "spent" ? Color.white : Color.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .kuraLiquidCapsule(tint: budgetDisplayModeOverride == "spent" ? store.accentColor : nil, interactive: true)
                    }
                    .buttonStyle(.plain)

                    Button {
                        budgetDisplayModeOverride = (budgetDisplayModeOverride == "remaining") ? nil : "remaining"
                    } label: {
                        Text(store.isThai ? "ดูยอดคงเหลือจริง" : "Remaining")
                            .font(store.appFont(size: 11, weight: .semibold))
                            .foregroundStyle(budgetDisplayModeOverride == "remaining" ? Color.white : Color.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .kuraLiquidCapsule(tint: budgetDisplayModeOverride == "remaining" ? store.accentColor : nil, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }

        }
        .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16))

        if filteredGoalBudgetPockets.isEmpty && standaloneBudgets.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "target")
                    .font(.largeTitle)
                    .foregroundStyle(store.accentColor.opacity(0.7))
                Text(store.isThai ? "ยังไม่มีเป้าหมายหรือวงเงินคุมงบ" : "No goals or budgets yet")
                    .font(store.appFont(size: 14, weight: .semibold))
                Text(store.isThai ? "กด + เพิ่ม เพื่อตั้งเป้าหมายออมหรือคุมงบรายจ่าย" : "Tap + Add to create a savings goal or budget")
                    .font(store.appFont(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(28)
            .kuraCardGlass(cornerRadius: 18)
            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 14, trailing: 16))
        } else {
            ForEach(filteredGoalBudgetPockets) { pocket in
                goalOrBudgetCard(pocket)
                    .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
            }
            ForEach(standaloneBudgets) { budget in
                standaloneBudgetCard(budget)
                    .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDeleteBudget = budget
                        } label: {
                            Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                        }
                                                .tint(.red)
                    }
                    .contextMenu {
                        Button { editingBudget = budget } label: {
                            Label(store.isThai ? "แก้ไขงบประมาณ" : "Edit Budget", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            pendingDeleteBudget = budget
                        } label: {
                            Label(store.isThai ? "ลบงบประมาณ" : "Delete", systemImage: "trash")
                        }
                                                .tint(.red)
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
                .font(store.appFont(size: 12, weight: .semibold))
                .foregroundStyle(active ? Color.white : Color.primary)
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
            : ((budgetDisplayModeOverride ?? "spent") == "spent" ? spentThisMonth : pocket.balance)

        let ratio: Double = {
            guard target > 0 else { return 0 }
            if isGoal {
                return min(1.0, max(0.0, pocket.balance / target))
            } else if (budgetDisplayModeOverride ?? "spent") == "spent" {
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
                        .font(store.appFont(size: 14, weight: .bold))
                        .foregroundStyle(pColor)
                        .frame(width: 36, height: 36)
                        .background(pColor.opacity(0.18), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(pocket.name)
                                .font(store.appFont(size: 14, weight: .bold))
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
                             : ((budgetDisplayModeOverride ?? "spent") == "spent"
                                ? (store.isThai ? "คุมงบ · ใช้ไปแล้วเดือนนี้" : "Budget · Spent this month")
                                : (store.isThai ? "คุมงบ · คงเหลือจริง" : "Budget · Remaining")))
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    KuraChevron()
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(KuraDateHelper.formatMoney(displayPrimary, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 19, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(isOverBudget ? Color.red : Color.primary)
                    Text("/ " + KuraDateHelper.formatMoney(target, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(ratio * 100))%")
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(isGoalReached ? Color.green : (isOverBudget ? Color.red : pColor))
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

    private func standaloneBudgetCard(_ budget: KuraBudget) -> some View {
        let bColor = Color(hex: budget.color ?? "#EA580C")
        let spent = store.budgetSpent(for: budget)
        let remaining = max(0, budget.limit - spent)
        let cycleLow = (budget.cycle ?? "monthly").lowercased()
        let isWeekly = cycleLow.contains("week") || cycleLow.contains("สัปดาห์")
        let isYearly = cycleLow.contains("year") || cycleLow.contains("annual") || cycleLow.contains("ปี")
        let isCustomCycle = cycleLow == "custom" || (budget.cycleDays != nil && budget.cycleDays != 7 && budget.cycleDays != 30 && budget.cycleDays != 31 && !isWeekly && !isYearly)
        let cycleLabel: String = {
            if isCustomCycle, let days = budget.cycleDays, days > 0 {
                return store.isThai ? "ทุก \(days) วัน" : "Every \(days)d"
            }
            if isWeekly { return store.isThai ? "รายสัปดาห์" : "Weekly" }
            if isYearly { return store.isThai ? "รายปี" : "Yearly" }
            return store.isThai ? "รายเดือน" : "Monthly"
        }()
        let planMode = (budget.displayMode ?? "spent").lowercased() == "remaining" ? "remaining" : "spent"
        let effectiveMode = budgetDisplayModeOverride ?? planMode
        let primaryVal = effectiveMode == "remaining" ? remaining : spent
        let ratio: Double = {
            guard budget.limit > 0 else { return 0 }
            if effectiveMode == "remaining" {
                return min(1.0, max(0.0, remaining / budget.limit))
            }
            return min(1.0, max(0.0, spent / budget.limit))
        }()
        let isOver = budget.limit > 0 && spent > budget.limit
        let kwList = (budget.keywords ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        return Button {
            editingBudget = budget
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: kuraSFSymbol(for: nil, pocketName: budget.name))
                        .font(store.appFont(size: 14, weight: .bold))
                        .foregroundStyle(bColor)
                        .frame(width: 36, height: 36)
                        .background(bColor.opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(budget.name)
                                .font(store.appFont(size: 14, weight: .bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if isOver {
                                Text(store.isThai ? "เกินงบ" : "Over")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.red, in: Capsule())
                            }
                        }
                        Text(store.isThai
                             ? "คุมงบ\(cycleLabel) · \(effectiveMode == "remaining" ? "คงเหลือ" : "ใช้ไปแล้ว")"
                             : "\(cycleLabel) Budget · \(effectiveMode == "remaining" ? "Remaining" : "Spent")")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    KuraChevron()
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(KuraDateHelper.formatMoney(primaryVal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 19, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(isOver ? Color.red : Color.primary)
                    Text("/ " + KuraDateHelper.formatMoney(budget.limit, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(ratio * 100))%")
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(isOver ? Color.red : bColor)
                }

                ProgressView(value: ratio)
                    .tint(isOver ? Color.red : bColor)

                if !kwList.isEmpty {
                    Text((store.isThai ? "คีย์เวิร์ด: " : "Keywords: ") + kwList.joined(separator: ", "))
                        .font(store.appFont(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kuraCardGlass(cornerRadius: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sub-tab 2: Portfolio DCA (Option C)

    @ViewBuilder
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
                            .font(store.appFont(size: 12, weight: .bold))
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .kuraLiquidCapsule(tint: active ? store.accentColor : nil, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            // Portfolio Current Value + Cost + P&L KPI Card
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.isThai ? "มูลค่าพอร์ตปัจจุบัน" : "Current Portfolio Value")
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(KuraDateHelper.formatMoney(totalPortfolioCurrentValue, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 28, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Color.primary)
                    }
                    Spacer()
                    let isGain = totalPortfolioPnL >= 0
                    let pnlColor: Color = totalPortfolioPnL == 0 ? .secondary : (isGain ? Color(hex: "#10B981") : Color.red)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text((isGain ? "+" : "") + KuraDateHelper.formatMoney(totalPortfolioPnL, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 13, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(pnlColor)
                        Text(String(format: "%@%.2f%%", isGain ? "+" : "", totalPortfolioPnLPct))
                            .font(store.appFont(size: 11, weight: .bold))
                            .foregroundStyle(pnlColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(pnlColor.opacity(0.14), in: Capsule())
                    }
                }

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "ต้นทุนรวม (DCA)" : "Total Cost")
                            .font(store.appFont(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(KuraDateHelper.formatMoney(totalDCACost, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 14, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(store.accentColor)
                    }
                    Spacer()
                    Text(store.isThai ? "\(filteredPortfolio.count) ไม้ · \(uniqueAssetsCount) สินทรัพย์" : "\(filteredPortfolio.count) buys · \(uniqueAssetsCount) assets")
                        .font(store.appFont(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .kuraCardGlass(cornerRadius: 22, tint: store.accentColor.opacity(0.08))

            // Cumulative DCA Chart
            if cumulativePoints.count >= 2 {
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.isThai ? "ยอดสะสมตามเวลา" : "Cumulative DCA")
                        .font(store.appFont(size: 14, weight: .bold))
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
                        .font(store.appFont(size: 14, weight: .bold))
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
                                        .font(store.appFont(size: 12, weight: .bold))
                                    Spacer()
                                    Text(String(format: "%.1f%%", slice.pct))
                                        .font(store.appFont(size: 11, weight: .regular))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .padding(16)
                .kuraCardGlass(cornerRadius: 22)
            }

        }
        .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 14, trailing: 16))

        Text(store.isThai ? "ประวัติการลงทุน" : "DCA Records")
            .font(store.appFont(size: 17, weight: .bold))
            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))

        if filteredPortfolio.isEmpty {
            Text(store.isThai ? "ยังไม่มีรายการลงทุน กด + เพิ่ม เพื่อเริ่มบันทึก" : "No DCA records yet")
                .font(store.appFont(size: 14, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(24)
                .kuraCardGlass(cornerRadius: 20)
                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
        } else {
            ForEach(Array(filteredPortfolio.enumerated()), id: \.element.id) { idx, item in
                let isFirst = (idx == 0)
                let isLast = (idx == filteredPortfolio.count - 1)
                Button {
                    editingPortfolio = item
                } label: {
                    HStack(spacing: 12) {
                        Text(item.symbol)
                            .font(store.appFont(size: 12, weight: .bold))
                            .foregroundStyle(store.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(store.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name)
                                .font(store.appFont(size: 14.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(KuraDateHelper.displayDateHeader(item.date, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                                .font(store.appFont(size: 11.5, weight: .regular))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if let note = item.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                                Text(note)
                                    .font(store.appFont(size: 11, weight: .regular))
                                    .foregroundStyle(Color.secondary.opacity(0.82))
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        let diff = item.currentValue - item.cost
                        let pct = item.cost > 0 ? (diff / item.cost) * 100.0 : 0
                        let gainColor: Color = diff == 0 ? .secondary : (diff > 0 ? Color(hex: "#10B981") : Color.red)
                        HStack(spacing: 8) {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(KuraDateHelper.formatMoney(item.currentValue, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(store.appFont(size: 14.5, weight: .bold))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .foregroundStyle(Color.primary)
                                HStack(spacing: 4) {
                                    Text((store.isThai ? "ทุน " : "Cost ") + KuraDateHelper.formatMoney(item.cost, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(store.appFont(size: 10, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    if abs(diff) > 0.005 {
                                        Text(String(format: "%@%.1f%%", diff >= 0 ? "+" : "", pct))
                                            .font(store.appFont(size: 10, weight: .bold))
                                            .foregroundStyle(gainColor)
                                    }
                                }
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            KuraChevron()
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button { editingPortfolio = item } label: {
                        Label(store.isThai ? "แก้ไขรายการ" : "Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        pendingDeletePortfolio = item
                    } label: {
                        Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                    }
                                                .tint(.red)
                }
                .kuraGroupedCardRow(isFirst: isFirst, isLast: isLast, cornerRadius: 20, scheme: scheme)
                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: isLast ? 14 : 0, trailing: 16))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        pendingDeletePortfolio = item
                    } label: {
                        Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                    }
                                                .tint(.red)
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
    @State private var currentValueText: String = ""
    @State private var date: Date = Date()
    @State private var note: String = ""
    @State private var showDeleteConfirm: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "สัญลักษณ์ (เช่น VOO, BTC, ทองคำ)" : "Symbol (e.g. VOO, BTC)", text: $symbol)
                TextField(store.isThai ? "ชื่อสินทรัพย์ (ถ้ามี)" : "Asset name (optional)", text: $name)
                TextField(store.isThai ? "ต้นทุนที่ลงทุน" : "Invested cost", text: $costText)
                    .keyboardType(.decimalPad)
                TextField(store.isThai ? "มูลค่าปัจจุบัน (เว้นว่าง = เท่ากับต้นทุน)" : "Current market value (optional)", text: $currentValueText)
                    .keyboardType(.decimalPad)
                DatePicker(store.isThai ? "วันที่ลงทุน" : "Date", selection: $date, displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: store.isThai ? "th_TH" : "en_US"))
                    .environment(\.calendar, Calendar(identifier: (store.isThai && store.useBuddhistEra) ? .buddhist : .gregorian))
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note, axis: .vertical)
                    .lineLimit(2...)

                if let editing {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label(store.isThai ? "ลบรายการนี้" : "Delete Record", systemImage: "trash")
                        }
                                                .tint(.red)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .alert(store.isThai ? "ยืนยันลบรายการลงทุน?" : "Delete Investment?", isPresented: $showDeleteConfirm) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let editing { store.deletePortfolioItem(id: editing.id) }
                    dismiss()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มรายการลงทุน DCA" : "Add DCA Entry") : (store.isThai ? "แก้ไขรายการลงทุน" : "Edit DCA Entry"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let c = Double(costText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let curParsed = Double(currentValueText.replacingOccurrences(of: ",", with: ""))
                        let curVal = (curParsed != nil && (curParsed ?? 0) >= 0 && !currentValueText.trimmingCharacters(in: .whitespaces).isEmpty) ? curParsed! : c
                        if c > 0 {
                            if let editing {
                                store.updatePortfolioItem(id: editing.id, symbol: symbol, name: name, date: date, cost: c, currentValue: curVal, note: note)
                            } else {
                                store.addPortfolioItem(symbol: symbol, name: name, date: date, cost: c, currentValue: curVal, note: note)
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
                    currentValueText = String(format: "%.2f", editing.currentValue)
                    date = KuraDateHelper.date(from: editing.date)
                    note = editing.note ?? ""
                }
            }
        }
    }
}


/// Unified Goal & Budget Creator/Editor with single toggle: "เชื่อมกระเป๋าเงิน (แสดงบนหน้าหลัก)".
struct UnifiedGoalBudgetEditorSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editingBudget: KuraBudget? = nil

    @State private var name: String = ""
    @State private var targetText: String = ""
    @State private var initialBalanceText: String = "0"
    @State private var mode: String = "goal" // "goal" | "budget"
    @State private var linkToPocket: Bool = true
    @State private var cycle: String = "monthly"
    @State private var cycleDaysText: String = "30"
    @State private var displayMode: String = "spent"
    @State private var spentText: String = "0"
    @State private var keywordsText: String = ""
    @State private var noteText: String = ""
    @State private var colorHex: String = "#EA580C"
    @State private var showDeleteConfirm: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section(store.isThai ? "ข้อมูลเป้าหมาย / งบประมาณ" : "Goal or Budget Details") {
                    TextField(store.isThai ? "ชื่อ (เช่น ออมซื้อของ, ค่าอาหาร, ค่ารถ)" : "Name", text: $name)
                    TextField(store.isThai ? "วงเงิน / ยอดเป้าหมาย" : "Target / Limit", text: $targetText)
                        .keyboardType(.decimalPad)

                    if editingBudget == nil {
                        Picker(store.isThai ? "ประเภท" : "Type", selection: $mode) {
                            Text(store.isThai ? "เป้าหมายออม" : "Savings Goal").tag("goal")
                            Text(store.isThai ? "คุมงบรายจ่าย" : "Spending Budget").tag("budget")
                        }
                        .pickerStyle(.segmented)
                    }
                }

                if editingBudget == nil {
                    Section {
                        Toggle(isOn: $linkToPocket) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.isThai ? "เชื่อมกระเป๋าเงิน (แสดงบนหน้าหลัก)" : "Link to Pocket (Show on Home)")
                                    .font(store.appFont(size: 14, weight: .semibold))
                                Text(linkToPocket
                                     ? (store.isThai ? "สร้างเป็นกระเป๋าเงินและแสดงบนหน้าภาพรวมด้วย" : "Creates a pocket shown on Home")
                                     : (store.isThai ? "ติดตามเฉพาะในหน้าเป้าหมาย ไม่รกหน้าหลัก" : "Tracked only inside Goals tab"))
                                    .font(store.appFont(size: 11, weight: .regular))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if linkToPocket {
                            TextField(store.isThai ? "ยอดเงินตั้งต้นในกระเป๋า" : "Starting pocket balance", text: $initialBalanceText)
                                .keyboardType(.decimalPad)
                        }
                    }
                }

                if !linkToPocket || editingBudget != nil {
                    Section(store.isThai ? "การติดตามงบอัตโนมัติ" : "Tracking Options") {
                        Picker(store.isThai ? "รอบการคำนวณ" : "Cycle", selection: $cycle) {
                            Text(store.isThai ? "รายสัปดาห์" : "Weekly").tag("weekly")
                            Text(store.isThai ? "รายเดือน" : "Monthly").tag("monthly")
                            Text(store.isThai ? "กำหนดวัน" : "Custom").tag("custom")
                        }
                        .pickerStyle(.segmented)

                        if cycle == "custom" {
                            TextField(store.isThai ? "จำนวนวันต่อรอบ (เช่น 14)" : "Cycle days (e.g. 14)", text: $cycleDaysText)
                                .keyboardType(.numberPad)
                        }

                        Picker(store.isThai ? "โหมดแสดงผล" : "Display Mode", selection: $displayMode) {
                            Text(store.isThai ? "ยอดใช้ไป" : "Spent").tag("spent")
                            Text(store.isThai ? "ยอดคงเหลือ" : "Remaining").tag("remaining")
                        }
                        .pickerStyle(.segmented)

                        TextField(store.isThai ? "ยอดใช้ไปปัจจุบัน (คอลัมน์ E)" : "Current spent", text: $spentText)
                            .keyboardType(.decimalPad)

                        TextField(store.isThai ? "คำค้นหาคั่นด้วยคอมม่า (เช่น ค่ารถ, bts, mrt)" : "Keywords (comma-separated)", text: $keywordsText)

                        TextField(store.isThai ? "หมายเหตุ (ไม่บังคับ)" : "Note (optional)", text: $noteText, axis: .vertical)
                            .lineLimit(2...)
                    }
                }

                Section(store.isThai ? "สีประจำรายการ" : "Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(KuraPalette.colorSwatches, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 30, height: 30)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: colorHex.uppercased() == hex.uppercased() ? 3 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if editingBudget != nil {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label(store.isThai ? "ลบงบประมาณนี้" : "Delete Budget", systemImage: "trash")
                        }
                                                .tint(.red)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editingBudget == nil ? (store.isThai ? "เพิ่มเป้าหมาย / งบ" : "New Goal or Budget") : (store.isThai ? "แก้ไขงบประมาณ" : "Edit Budget"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let targetVal = Double(targetText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let spentVal = Double(spentText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let resolvedDays: Int = {
                            if cycle == "custom" {
                                return max(1, Int(cycleDaysText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 30)
                            }
                            return cycle == "weekly" ? 7 : 30
                        }()
                        let kwList = keywordsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        if let editingBudget {
                            store.updateBudget(
                                id: editingBudget.id,
                                name: name,
                                limit: targetVal,
                                cycle: cycle,
                                cycleDays: resolvedDays,
                                keywords: kwList,
                                color: colorHex,
                                displayMode: displayMode,
                                spent: spentVal,
                                note: noteText
                            )
                        } else if linkToPocket {
                            let startBal = Double(initialBalanceText.replacingOccurrences(of: ",", with: "")) ?? 0
                            store.addPocket(
                                name: name,
                                balance: startBal,
                                color: colorHex,
                                icon: mode == "goal" ? "piggy-bank" : "wallet",
                                role: mode,
                                goalTarget: mode == "goal" ? targetVal : 0,
                                budgetLimit: mode == "budget" ? targetVal : 0
                            )
                        } else {
                            store.addBudget(
                                name: name,
                                limit: targetVal,
                                cycle: cycle,
                                cycleDays: resolvedDays,
                                keywords: kwList,
                                color: colorHex,
                                displayMode: displayMode,
                                spent: spentVal,
                                note: noteText,
                                role: mode
                            )
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (Double(targetText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                }
            }
            .alert(store.isThai ? "ยืนยันลบงบประมาณ?" : "Delete this budget?", isPresented: $showDeleteConfirm) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let editingBudget {
                        store.deleteBudget(id: editingBudget.id)
                    }
                    dismiss()
                }
            }
            .onAppear {
                if let b = editingBudget {
                    name = b.name
                    targetText = String(format: "%.0f", b.limit)
                    linkToPocket = false
                    mode = (b.role ?? "budget").lowercased() == "goal" ? "goal" : "budget"
                    let cLow = (b.cycle ?? "monthly").lowercased()
                    if cLow == "custom" || (b.cycleDays != nil && b.cycleDays != 7 && b.cycleDays != 30 && b.cycleDays != 31 && !cLow.contains("week") && !cLow.contains("month")) {
                        cycle = "custom"
                    } else if cLow.contains("week") || cLow.contains("สัปดาห์") {
                        cycle = "weekly"
                    } else {
                        cycle = "monthly"
                    }
                    cycleDaysText = String(b.resolvedCycleDays)
                    displayMode = (b.displayMode ?? "spent").lowercased() == "remaining" ? "remaining" : "spent"
                    spentText = String(format: "%.0f", b.spent ?? 0)
                    keywordsText = (b.keywords ?? []).joined(separator: ", ")
                    noteText = b.note ?? ""
                    colorHex = b.color ?? "#EA580C"
                }
            }
        }
    }
}
