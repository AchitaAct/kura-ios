import SwiftUI
import Charts

struct StatsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var popToTopTrigger: Int = 0
    var onOpenQuickLog: (KuraTxType) -> Void

    @State private var selectedMonthKey: String = KuraDateHelper.currentMonthKey()
    @State private var showAllTime: Bool = false
    @State private var mode: String = "expense" // "expense" | "income" | "transfer"
    @State private var compareMode: String = "mtd" // "mtd" (วันที่ 1–N) | "full" (เต็มเดือน)

    private static let gregorianCal = Calendar(identifier: .gregorian)
    private var currentMonthKey: String { KuraDateHelper.currentMonthKey() }
    private var isViewingCurrentMonth: Bool { selectedMonthKey == currentMonthKey }

    private var scopedTxs: [KuraTransaction] {
        if showAllTime { return store.state.txs }
        return store.state.txs.filter { KuraDateHelper.monthKey(from: $0.date) == selectedMonthKey }
    }

    private var totalIncome: Double {
        scopedTxs.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
    }

    private var totalExpense: Double {
        scopedTxs.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
    }

    private var totalTransfer: Double {
        // Count each transfer once
        scopedTxs.filter { $0.type == "transfer" }.reduce(0) { $0 + $1.amount }
    }

    private var netAmount: Double { totalIncome - totalExpense }

    struct PocketSlice: Identifiable {
        let id: String
        let name: String
        let colorHex: String
        let amount: Double
        let pct: Double
    }

    private var breakdownSlices: [PocketSlice] {
        var totals: [String: Double] = [:]
        for tx in scopedTxs where tx.type == mode {
            totals[tx.pocketId, default: 0] += tx.amount
        }
        let grand = totals.values.reduce(0, +)
        guard grand > 0 else { return [] }
        return totals.map { pid, amt in
            let p = store.pocket(for: pid)
            return PocketSlice(
                id: pid,
                name: p?.name ?? store.pocketName(for: pid),
                colorHex: p?.color ?? "#EA580C",
                amount: amt,
                pct: (amt / grand) * 100
            )
        }
        .sorted { $0.amount > $1.amount }
    }

    struct PocketDelta: Identifiable {
        let id: String
        let name: String
        let colorHex: String
        let currentVal: Double
        let prevVal: Double
        var diff: Double { currentVal - prevVal }
    }

    /// Top 3 changed pockets comparing current month vs previous month (either 1..N MTD or full month).
    private var top3ChangedPockets: [PocketDelta] {
        let prevMonthKey = KuraDateHelper.monthKey(offsetBy: -1, from: selectedMonthKey)
        let todayDay = Self.gregorianCal.component(.day, from: Date())
        let effectiveCompare = isViewingCurrentMonth ? compareMode : "full"
        let mtdCutoff = effectiveCompare == "mtd" ? todayDay : 31

        func sumExpense(monthKey: String, maxDay: Int) -> [String: Double] {
            var map: [String: Double] = [:]
            for tx in store.state.txs where tx.type == "expense" && KuraDateHelper.monthKey(from: tx.date) == monthKey {
                let day = KuraDateHelper.parsedDate(from: tx.date).map { Self.gregorianCal.component(.day, from: $0) } ?? (Int(tx.date.suffix(2)) ?? 1)
                if day <= maxDay {
                    map[tx.pocketId, default: 0] += tx.amount
                }
            }
            return map
        }

        let curMap = sumExpense(monthKey: selectedMonthKey, maxDay: mtdCutoff)
        let prevMap = sumExpense(monthKey: prevMonthKey, maxDay: mtdCutoff)
        let allIds = Set(curMap.keys).union(prevMap.keys)

        return allIds.map { pid in
            let p = store.pocket(for: pid)
            return PocketDelta(
                id: pid,
                name: p?.name ?? store.pocketName(for: pid),
                colorHex: p?.color ?? "#EA580C",
                currentVal: curMap[pid] ?? 0,
                prevVal: prevMap[pid] ?? 0
            )
        }
        .sorted { abs($0.diff) > abs($1.diff) }
        .prefix(3)
        .map { $0 }
    }

    struct MonthlyBarPoint: Identifiable {
        let id: String
        let monthLabel: String
        let kind: String
        let amount: Double
    }

    private var sixMonthPoints: [MonthlyBarPoint] {
        let keys = KuraDateHelper.recentMonthKeys(count: 6)
        var points: [MonthlyBarPoint] = []
        for mk in keys {
            let label = KuraDateHelper.shortMonthLabel(mk, isThai: store.isThai)
            let txs = store.state.txs.filter { KuraDateHelper.monthKey(from: $0.date) == mk }
            let inc = txs.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
            let exp = txs.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
            points.append(MonthlyBarPoint(id: mk + "_inc", monthLabel: label, kind: store.isThai ? "รายรับ" : "Income", amount: inc))
            points.append(MonthlyBarPoint(id: mk + "_exp", monthLabel: label, kind: store.isThai ? "รายจ่าย" : "Expense", amount: exp))
        }
        return points
    }

    var body: some View {
        ZStack(alignment: .top) {
            KuraAmbientBackdrop()

            VStack(spacing: 0) {
                KuraTopHeaderBar(
                    subtitle: store.isThai ? "สรุป" : "Summary",
                    primaryTitle: store.isThai ? "บันทึก" : "Log",
                    primaryIcon: "plus",
                    onPrimaryAction: { onOpenQuickLog(.expense) }
                )

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 22) {
                            Color.clear.frame(height: 0).id("statsTop")
                            periodBar
                            kpiRow
                            Divider().opacity(0.35)
                            modeSwitcherCard
                            if !showAllTime {
                                Divider().opacity(0.35)
                                topChangedPocketsCard
                            }
                            Divider().opacity(0.35)
                            sixMonthTrendCard
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 108)
                    }
                    .refreshable {
                        await store.pullFromGoogleSheet()
                    }
                    .onChange(of: popToTopTrigger) { _, _ in
                        withAnimation(.snappy) {
                            proxy.scrollTo("statsTop", anchor: .top)
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .clipped()
            }
        }
    }

    private var periodBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    showAllTime = false
                    selectedMonthKey = KuraDateHelper.monthKey(offsetBy: -1, from: selectedMonthKey)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(store.appFont(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)

                Text(showAllTime
                     ? (store.isThai ? "ข้อมูลทั้งหมด" : "All Time")
                     : KuraDateHelper.monthDisplay(selectedMonthKey, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                    .font(store.appFont(size: 14, weight: .bold))
                    .frame(minWidth: 96)

                Button {
                    if !showAllTime && selectedMonthKey < currentMonthKey {
                        selectedMonthKey = KuraDateHelper.monthKey(offsetBy: 1, from: selectedMonthKey)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle((showAllTime || selectedMonthKey >= currentMonthKey) ? Color.secondary.opacity(0.35) : Color.primary)
                        .frame(width: 28, height: 28)
                        .kuraLiquidCircle(interactive: !showAllTime && selectedMonthKey < currentMonthKey)
                }
                .buttonStyle(.plain)
                .disabled(showAllTime || selectedMonthKey >= currentMonthKey)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .kuraLiquidCapsule(interactive: false)

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showAllTime.toggle()
                }
            } label: {
                Text(store.isThai ? "ทั้งหมด" : "All")
                    .font(store.appFont(size: 12, weight: .bold))
                    .foregroundStyle(showAllTime ? .white : .primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .kuraLiquidCapsule(tint: showAllTime ? store.accentColor : nil, interactive: true)
            }
            .buttonStyle(.plain)
        }
    }

    private var kpiRow: some View {
        HStack(spacing: 12) {
            kpiMetric(title: store.isThai ? "รายรับ" : "Income", value: totalIncome, color: Color(hex: "#10B981"))
            Divider().frame(height: 32).opacity(0.4)
            kpiMetric(title: store.isThai ? "รายจ่าย" : "Expense", value: totalExpense, color: .red)
            Divider().frame(height: 32).opacity(0.4)
            kpiMetric(title: store.isThai ? "สุทธิ" : "Net", value: netAmount, color: netAmount >= 0 ? Color(hex: "#10B981") : .red)
        }
        .padding(.vertical, 4)
    }

    private func kpiMetric(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(store.appFont(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(value, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var modeSwitcherCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            KuraSegmentedPill(
                selection: $mode,
                items: [
                    ("expense", store.isThai ? "↑ รายจ่าย" : "↑ Expense", nil),
                    ("income", store.isThai ? "↓ รายรับ" : "↓ Income", nil),
                    ("transfer", store.isThai ? "⇄ ย้ายเงิน" : "⇄ Transfer", nil)
                ]
            )

            let currentTotal = mode == "income" ? totalIncome : (mode == "transfer" ? totalTransfer : totalExpense)

            if breakdownSlices.isEmpty {
                Text(store.isThai ? "ไม่มีรายการในช่วงเวลานี้" : "No transactions in this period")
                    .font(store.appFont(size: 14, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                ZStack {
                    Chart(breakdownSlices) { slice in
                        SectorMark(
                            angle: .value("Amount", slice.amount),
                            innerRadius: .ratio(0.62),
                            angularInset: 2
                        )
                        .cornerRadius(6)
                        .foregroundStyle(Color(hex: slice.colorHex))
                    }
                    .frame(height: 190)

                    VStack(spacing: 2) {
                        Text(mode == "income" ? (store.isThai ? "รวมรายรับ" : "Total Income")
                             : (mode == "transfer" ? (store.isThai ? "รวมย้ายเงิน" : "Total Transfer")
                                : (store.isThai ? "รวมรายจ่าย" : "Total Expense")))
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                        Text(KuraDateHelper.formatMoney(currentTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 14, weight: .bold))
                            .monospacedDigit()
                    }
                }

                VStack(spacing: 8) {
                    ForEach(breakdownSlices) { slice in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color(hex: slice.colorHex))
                                .frame(width: 10, height: 10)
                            Text(slice.name)
                                .font(store.appFont(size: 14, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Text(String(format: "%.1f%%", slice.pct))
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(.secondary)
                            Text(KuraDateHelper.formatMoney(slice.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(store.appFont(size: 14, weight: .bold))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private var topChangedPocketsCard: some View {
        let todayDay = Self.gregorianCal.component(.day, from: Date())
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.isThai ? "กระเป๋าที่เปลี่ยนแปลงมากสุด" : "Top Changed Pockets")
                    .font(store.appFont(size: 14, weight: .bold))
                Spacer()
                if isViewingCurrentMonth {
                    HStack(spacing: 4) {
                        Button {
                            compareMode = "mtd"
                        } label: {
                            Text(store.isThai ? "วันที่ 1–\(todayDay)" : "Day 1–\(todayDay)")
                                .font(store.appFont(size: 11, weight: .semibold))
                                .foregroundStyle(compareMode == "mtd" ? .white : .secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .kuraLiquidCapsule(tint: compareMode == "mtd" ? store.accentColor : nil, interactive: true)
                        }
                        .buttonStyle(.plain)

                        Button {
                            compareMode = "full"
                        } label: {
                            Text(store.isThai ? "เต็มเดือน" : "Full Month")
                                .font(store.appFont(size: 11, weight: .semibold))
                                .foregroundStyle(compareMode == "full" ? .white : .secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .kuraLiquidCapsule(tint: compareMode == "full" ? store.accentColor : nil, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text(store.isThai ? "เทียบเต็มเดือน" : "Full Month")
                        .font(store.appFont(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .kuraLiquidCapsule(interactive: false)
                }
            }

            if top3ChangedPockets.isEmpty {
                Text(store.isThai ? "ยังไม่มีข้อมูลเปรียบเทียบกับเดือนก่อน" : "Not enough data to compare with last month")
                    .font(store.appFont(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(top3ChangedPockets) { item in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(hex: item.colorHex))
                            .frame(width: 9, height: 9)
                        Text(item.name)
                            .font(store.appFont(size: 14, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        Text((item.diff >= 0 ? "+" : "") + KuraDateHelper.formatMoney(item.diff, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 14, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(item.diff > 0 ? .red : .green)
                    }
                }
            }
        }
    }

    private var sixMonthTrendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.isThai ? "แนวโน้มรายรับ-รายจ่าย 6 เดือน" : "6-Month Income vs Expense")
                .font(store.appFont(size: 14, weight: .bold))

            Chart(sixMonthPoints) { pt in
                BarMark(
                    x: .value("Month", pt.monthLabel),
                    y: .value("Amount", pt.amount)
                )
                .position(by: .value("Kind", pt.kind))
                .foregroundStyle(pt.kind == (store.isThai ? "รายรับ" : "Income") ? Color.green : Color.red)
                .cornerRadius(4)
            }
            .chartYAxis(store.state.privacy ? .hidden : .automatic)
            .frame(height: 190)
        }
    }
}
