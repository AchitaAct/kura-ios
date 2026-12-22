import SwiftUI
import Charts

private struct DCATimelinePoint: Identifiable {
    let id: String
    let date: Date
    let cumulativeCost: Double
}

struct GoalsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    @State private var topTab: Int = 0 // 0 = Goals & Budgets, 1 = Portfolio DCA
    @State private var filter: String = "all"
    @State private var dcaRange: String = "ALL" // 3M, 1Y, ALL
    @State private var showAddGoalPocket: Bool = false
    @State private var editingPocket: KuraPocket? = nil
    @State private var showAddPortfolio: Bool = false

    private var goalPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.goalTarget ?? 0) > 0 || $0.role == "goal" }
    }

    private var budgetPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.budgetLimit ?? 0) > 0 || $0.role == "budget" }
    }

    private var totalSaved: Double { goalPockets.reduce(0) { $0 + $1.balance } }
    private var totalRemainingBudget: Double { budgetPockets.reduce(0) { $0 + $1.balance } }

    // DCA Portfolio computations
    private var filteredPortfolio: [KuraPortfolioItem] {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        return store.state.portfolio.filter { item in
            let d = KuraDateHelper.date(from: item.date)
            if dcaRange == "3M" {
                let cutoff = cal.date(byAdding: .month, value: -3, to: now) ?? now
                return d >= cutoff
            } else if dcaRange == "1Y" {
                let cutoff = cal.date(byAdding: .year, value: -1, to: now) ?? now
                return d >= cutoff
            }
            return true
        }.sorted { $0.date > $1.date }
    }

    private var totalDCACost: Double {
        filteredPortfolio.reduce(0) { $0 + $1.cost }
    }

    private var totalDCAValue: Double {
        filteredPortfolio.reduce(0) { $0 + $1.currentValue }
    }

    private var dcaProfit: Double {
        totalDCAValue - totalDCACost
    }

    private var dcaProfitPct: Double {
        totalDCACost > 0 ? (dcaProfit / totalDCACost) * 100.0 : 0
    }

    private var cumulativeDCAPoints: [DCATimelinePoint] {
        let asc = filteredPortfolio.sorted { $0.date < $1.date }
        var running: Double = 0
        return asc.map { item in
            running += item.cost
            return DCATimelinePoint(id: item.id, date: KuraDateHelper.date(from: item.date), cumulativeCost: running)
        }
    }

    private var assetAllocation: [(symbol: String, total: Double, color: Color)] {
        let grouped = Dictionary(grouping: filteredPortfolio, by: \.symbol)
        let sorted = grouped.map { sym, list in
            (symbol: sym, total: list.reduce(0) { $0 + $1.currentValue })
        }.sorted { $0.total > $1.total }

        return sorted.enumerated().map { idx, item in
            let hex = KuraPalette.colorSwatches[idx % KuraPalette.colorSwatches.count]
            return (item.symbol, item.total, Color(hex: hex))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("", selection: $topTab) {
                        Text(store.isThai ? "เป้าหมาย & งบ" : "Goals & Budgets").tag(0)
                        Text(store.isThai ? "พอร์ตลงทุน DCA" : "DCA Portfolio").tag(1)
                    }
                    .pickerStyle(.segmented)

                    if topTab == 0 {
                        goalsAndBudgetsTab
                    } else {
                        portfolioDCATab
                    }
                }
                .padding(16)
            }
            .background(KuraAmbientBackdrop())
            .navigationTitle(topTab == 0 ? (store.isThai ? "เป้าหมายและงบ" : "Goals & Budgets") : (store.isThai ? "พอร์ตลงทุน DCA" : "DCA Portfolio"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if topTab == 0 {
                            showAddGoalPocket = true
                        } else {
                            showAddPortfolio = true
                        }
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .tint(KuraPalette.accent)
                }
            }
            .sheet(isPresented: $showAddGoalPocket) {
                PocketEditorSheet(defaultRole: filter == "budget" ? "budget" : "goal")
                    .environmentObject(store)
            }
            .sheet(item: $editingPocket) { pk in
                PocketEditorSheet(editing: pk)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showAddPortfolio) {
                AddPortfolioSheet()
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: - Tab 0: Goals & Budgets

    @ViewBuilder
    private var goalsAndBudgetsTab: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(id: "all", label: (store.isThai ? "ทั้งหมด " : "All ") + "(\(goalPockets.count + budgetPockets.count))")
                filterChip(id: "goal", label: (store.isThai ? "เป้าหมายออม " : "Goals ") + "(\(goalPockets.count))")
                filterChip(id: "budget", label: (store.isThai ? "งบคงเหลือ " : "Budgets ") + "(\(budgetPockets.count))")
            }
            .padding(.vertical, 2)
        }

        HStack(spacing: 12) {
            miniStat(title: store.isThai ? "ออมรวม" : "Saved", value: totalSaved, color: .green)
            miniStat(title: store.isThai ? "งบคงเหลือ" : "Left", value: totalRemainingBudget, color: .orange)
        }

        if filter == "all" || filter == "goal" {
            sectionBlock(
                title: store.isThai ? "เป้าหมายออมเงิน" : "Savings Goals",
                pockets: goalPockets,
                isGoal: true
            )
        }
        if filter == "all" || filter == "budget" {
            sectionBlock(
                title: store.isThai ? "งบคุมรายจ่าย" : "Budgets",
                pockets: budgetPockets,
                isGoal: false
            )
        }
    }

    // MARK: - Tab 1: Portfolio DCA

    @ViewBuilder
    private var portfolioDCATab: some View {
        HStack(spacing: 8) {
            ForEach(["3M", "1Y", "ALL"], id: \.self) { range in
                let active = dcaRange == range
                Button {
                    withAnimation(.snappy) { dcaRange = range }
                } label: {
                    Text(range == "ALL" ? (store.isThai ? "ทั้งหมด" : "All") : range)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(active ? .white : .primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .kuraLiquidCapsule(tint: active ? KuraPalette.accent : nil, interactive: true)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }

        HStack(spacing: 12) {
            miniStat(title: store.isThai ? "ต้นทุนสะสม" : "Invested", value: totalDCACost, color: .blue)
            VStack(alignment: .leading, spacing: 4) {
                Text(store.isThai ? "มูลค่าพอร์ต" : "Current Value")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(KuraDateHelper.formatMoney(totalDCAValue, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                    .font(.headline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(dcaProfit >= 0 ? .green : .red)
                if totalDCACost > 0 {
                    Text(String(format: "%+.1f%%", dcaProfitPct))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(dcaProfit >= 0 ? .green : .red)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kuraLiquidGlass(cornerRadius: 18, tint: (dcaProfit >= 0 ? Color.green : Color.red).opacity(0.08), interactive: false)
        }

        if filteredPortfolio.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 32))
                    .foregroundStyle(.secondary)
                Text(store.isThai ? "ยังไม่มีรายการ DCA กด + มุมขวาบนเพื่อบันทึกไม้ลงทุน" : "No DCA entries yet. Tap + to record an investment.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
        } else {
            // Cumulative Line + Area Chart
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "ยอดลงทุนสะสมตามเวลา" : "Cumulative DCA Growth")
                    .font(.headline)
                Chart(cumulativeDCAPoints) { pt in
                    AreaMark(
                        x: .value("Date", pt.date),
                        y: .value("Total", pt.cumulativeCost)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [KuraPalette.accent.opacity(0.35), KuraPalette.accent.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Date", pt.date),
                        y: .value("Total", pt.cumulativeCost)
                    )
                    .foregroundStyle(KuraPalette.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                .frame(height: 185)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(KuraPalette.card(for: scheme)))

            // Asset Allocation Donut
            if !assetAllocation.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(store.isThai ? "สัดส่วนสินทรัพย์" : "Asset Allocation")
                        .font(.headline)
                    Chart(assetAllocation, id: \.symbol) { item in
                        SectorMark(
                            angle: .value("Value", item.total),
                            innerRadius: .ratio(0.58),
                            angularInset: 2
                        )
                        .foregroundStyle(item.color)
                        .cornerRadius(6)
                    }
                    .frame(height: 175)

                    ForEach(assetAllocation, id: \.symbol) { item in
                        let pct = totalDCAValue > 0 ? Int((item.total / totalDCAValue) * 100) : 0
                        HStack {
                            Circle().fill(item.color).frame(width: 10, height: 10)
                            Text(item.symbol).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(pct)%").font(.caption).foregroundStyle(.secondary)
                            Text(KuraDateHelper.formatMoney(item.total, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(KuraPalette.card(for: scheme)))
            }

            // DCA Entries List
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isThai ? "ประวัติไม้ลงทุน" : "DCA Entries")
                    .font(.headline)
                ForEach(filteredPortfolio) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.symbol)
                                .font(.subheadline.weight(.bold))
                            Text(item.date + (item.name != item.symbol ? " · \(item.name)" : ""))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(KuraDateHelper.formatMoney(item.cost, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            if abs(item.currentValue - item.cost) > 0.01 {
                                Text((store.isThai ? "มูลค่า " : "Now ") + KuraDateHelper.formatMoney(item.currentValue, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.caption2)
                                    .foregroundStyle(item.currentValue >= item.cost ? .green : .red)
                            }
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(KuraPalette.card(for: scheme)))
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deletePortfolioItem(id: item.id)
                        } label: {
                            Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func filterChip(id: String, label: String) -> some View {
        let active = filter == id
        return Button {
            withAnimation(.snappy) { filter = id }
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(active ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .kuraLiquidCapsule(tint: active ? KuraPalette.accent : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func miniStat(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(value, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kuraLiquidGlass(cornerRadius: 18, tint: color.opacity(0.08), interactive: false)
    }

    @ViewBuilder
    private func sectionBlock(title: String, pockets: [KuraPocket], isGoal: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            if pockets.isEmpty {
                Text(store.isThai ? "กด + มุมขวาบนเพื่อเพิ่ม หรือซิงก์จาก Google Sheet" : "Tap + to add or pull from Google Sheet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
            } else {
                ForEach(pockets) { pk in
                    let target = max(1, isGoal ? (pk.goalTarget ?? 1) : (pk.budgetLimit ?? 1))
                    let ratio = min(1.0, max(0.0, pk.balance / target))
                    Button {
                        editingPocket = pk
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(pk.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(KuraDateHelper.formatMoney(pk.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                            }
                            ProgressView(value: ratio)
                                .tint(Color(hex: pk.color))
                            HStack {
                                Text((isGoal ? (store.isThai ? "เป้าหมาย " : "Target ") : (store.isThai ? "งบ " : "Limit ")) + KuraDateHelper.formatMoney(target, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Int(ratio * 100))%")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct AddPortfolioSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    @State private var symbol: String = ""
    @State private var name: String = ""
    @State private var costText: String = ""
    @State private var currentValueText: String = ""
    @State private var date: Date = Date()
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(store.isThai ? "สินทรัพย์ / กองทุน" : "Asset") {
                    TextField(store.isThai ? "ชื่อย่อ (เช่น VOO, BTC, K-USXNDQ)" : "Symbol (e.g. VOO, BTC)", text: $symbol)
                        .textInputAutocapitalization(.characters)
                    TextField(store.isThai ? "ชื่อเต็ม (ไม่บังคับ)" : "Full name (optional)", text: $name)
                }
                Section(store.isThai ? "จำนวนเงินลงทุน" : "Amount") {
                    TextField(store.isThai ? "ต้นทุนที่ซื้อ" : "Cost invested", text: $costText)
                        .keyboardType(.decimalPad)
                    TextField(store.isThai ? "มูลค่าปัจจุบัน (ว่างไว้ = เท่าต้นทุน)" : "Current value (optional)", text: $currentValueText)
                        .keyboardType(.decimalPad)
                    DatePicker(store.isThai ? "วันที่ซื้อ" : "Date", selection: $date, displayedComponents: .date)
                    TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)
                }
            }
            .navigationTitle(store.isThai ? "บันทึกไม้ลงทุน DCA" : "New DCA Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let cost = Double(costText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let cur = Double(currentValueText.replacingOccurrences(of: ",", with: ""))
                        store.addPortfolioItem(symbol: symbol, name: name, date: date, cost: cost, currentValue: cur, note: note)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(symbol.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (Double(costText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                }
            }
        }
    }
}
