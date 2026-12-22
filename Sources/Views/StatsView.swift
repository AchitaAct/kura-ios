import SwiftUI
import Charts

private struct MonthlyBarPoint: Identifiable {
    let id: String
    let monthLabel: String
    let series: String
    let amount: Double
}

struct StatsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    @State private var selectedMonthKey: String = KuraDateHelper.currentMonthKey()
    @State private var showAllTime: Bool = false
    @State private var txMode: KuraTxType = .expense

    private var currentMonthKey: String { KuraDateHelper.currentMonthKey() }

    private var scopedTxs: [KuraTransaction] {
        if showAllTime { return store.state.txs }
        return store.state.txs.filter { $0.date.hasPrefix(selectedMonthKey) }
    }

    private var totalIncome: Double {
        scopedTxs.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
    }

    private var totalExpense: Double {
        scopedTxs.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
    }

    private var netFlow: Double {
        totalIncome - totalExpense
    }

    private var modeBreakdown: [(id: String, name: String, total: Double, color: Color)] {
        let filtered = scopedTxs.filter { $0.type == txMode.rawValue }
        let grouped = Dictionary(grouping: filtered, by: \.pocketId)
        return grouped.compactMap { pid, items in
            let sum = items.reduce(0) { $0 + $1.amount }
            guard sum > 0 else { return nil }
            let pk = store.state.pockets.first(where: { $0.id == pid })
            return (pid, pk?.name ?? (store.isThai ? "อื่นๆ" : "Other"), sum, Color(hex: pk?.color ?? "#EA580C"))
        }.sorted { $0.total > $1.total }
    }

    private var modeTotal: Double {
        modeBreakdown.reduce(0) { $0 + $1.total }
    }

    private var sixMonthSeries: [MonthlyBarPoint] {
        let keys = KuraDateHelper.recentMonthKeys(count: 6)
        var points: [MonthlyBarPoint] = []
        let incLabel = store.isThai ? "รายรับ" : "Income"
        let expLabel = store.isThai ? "รายจ่าย" : "Expense"
        for key in keys {
            let label = KuraDateHelper.shortMonthLabel(key, isThai: store.isThai)
            let mTxs = store.state.txs.filter { $0.date.hasPrefix(key) }
            let inc = mTxs.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
            let exp = mTxs.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
            points.append(MonthlyBarPoint(id: key + "_inc", monthLabel: label, series: incLabel, amount: inc))
            points.append(MonthlyBarPoint(id: key + "_exp", monthLabel: label, series: expLabel, amount: exp))
        }
        return points
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Month Selector + All Time Toggle
                    HStack(spacing: 10) {
                        Button {
                            showAllTime = false
                            selectedMonthKey = KuraDateHelper.monthKey(offsetBy: -1, from: selectedMonthKey)
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 34, height: 34)
                                .kuraLiquidCircle(interactive: true)
                        }
                        .buttonStyle(.plain)

                        Text(showAllTime ? (store.isThai ? "ทุกเดือน (ทั้งหมด)" : "All Time") : KuraDateHelper.monthDisplay(selectedMonthKey, isThai: store.isThai))
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)

                        Button {
                            showAllTime = false
                            let next = KuraDateHelper.monthKey(offsetBy: 1, from: selectedMonthKey)
                            if next <= currentMonthKey {
                                selectedMonthKey = next
                            }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 34, height: 34)
                                .kuraLiquidCircle(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(!showAllTime && selectedMonthKey >= currentMonthKey)
                        .opacity((!showAllTime && selectedMonthKey >= currentMonthKey) ? 0.35 : 1.0)

                        Button {
                            withAnimation(.snappy) { showAllTime.toggle() }
                        } label: {
                            Text(store.isThai ? "ทั้งหมด" : "All")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(showAllTime ? .white : .primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .kuraLiquidCapsule(tint: showAllTime ? KuraPalette.accent : nil, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }

                    // Summary Row
                    HStack(spacing: 10) {
                        statCard(title: store.isThai ? "รายรับ" : "Income", value: totalIncome, color: .green)
                        statCard(title: store.isThai ? "รายจ่าย" : "Expense", value: totalExpense, color: .red)
                        statCard(title: store.isThai ? "สุทธิ" : "Net", value: netFlow, color: netFlow >= 0 ? .mint : .orange)
                    }

                    // Mode Switcher + Donut Breakdown
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("", selection: $txMode) {
                            ForEach(KuraTxType.allCases) { mode in
                                Text(mode.label(isThai: store.isThai)).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        HStack {
                            Text(store.isThai ? "สัดส่วน\(txMode.label(isThai: true))ตามกระเป๋า" : "\(txMode.label(isThai: false)) by Pocket")
                                .font(.headline)
                            Spacer()
                            Text(KuraDateHelper.formatMoney(modeTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        if modeBreakdown.isEmpty {
                            Text(store.isThai ? "ยังไม่มีข้อมูลในช่วงเวลานี้" : "No data for this period")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 140)
                        } else {
                            Chart(modeBreakdown, id: \.id) { item in
                                SectorMark(
                                    angle: .value("Amount", item.total),
                                    innerRadius: .ratio(0.58),
                                    angularInset: 2
                                )
                                .foregroundStyle(item.color)
                                .cornerRadius(6)
                            }
                            .frame(height: 200)

                            ForEach(modeBreakdown, id: \.id) { item in
                                let pct = modeTotal > 0 ? Int((item.total / modeTotal) * 100) : 0
                                HStack {
                                    Circle().fill(item.color).frame(width: 10, height: 10)
                                    Text(item.name).font(.subheadline)
                                    Spacer()
                                    Text("\(pct)%")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 38, alignment: .trailing)
                                    Text(KuraDateHelper.formatMoney(item.total, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(KuraPalette.card(for: scheme)))

                    // 6-Month Bar Chart Comparison
                    VStack(alignment: .leading, spacing: 12) {
                        Text(store.isThai ? "เปรียบเทียบรายรับ–รายจ่าย 6 เดือน" : "6-Month Income vs Expense")
                            .font(.headline)

                        Chart(sixMonthSeries) { point in
                            BarMark(
                                x: .value("Month", point.monthLabel),
                                y: .value("Amount", point.amount)
                            )
                            .foregroundStyle(by: .value("Type", point.series))
                            .position(by: .value("Type", point.series))
                            .cornerRadius(5)
                        }
                        .chartForegroundStyleScale([
                            (store.isThai ? "รายรับ" : "Income"): Color.green,
                            (store.isThai ? "รายจ่าย" : "Expense"): KuraPalette.accent
                        ])
                        .frame(height: 210)
                    }
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(KuraPalette.card(for: scheme)))
                }
                .padding(16)
            }
            .background(KuraAmbientBackdrop())
            .navigationTitle(store.isThai ? "สถิติ" : "Stats")
        }
    }

    private func statCard(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(value, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(color)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kuraLiquidGlass(cornerRadius: 18, tint: color.opacity(0.08), interactive: false)
    }
}
