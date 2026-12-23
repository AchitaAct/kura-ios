import SwiftUI

struct CalendarOverviewSection: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var monthKey: String? = nil
    let onSelectTx: (KuraTransaction) -> Void

    @State private var displayMonthKey: String = KuraDateHelper.currentMonthKey()
    @State private var selectedDay: Int = Calendar(identifier: .gregorian).component(.day, from: Date())

    private let cal = Calendar(identifier: .gregorian)
    private let weekdaysTH = ["อา", "จ", "อ", "พ", "พฤ", "ศ", "ส"]
    private let weekdaysEN = ["S", "M", "T", "W", "T", "F", "S"]

    private var monthDate: Date {
        let f = DateFormatter()
        f.calendar = cal
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: displayMonthKey + "-01") ?? Date()
    }

    private var daysInMonth: Int {
        cal.range(of: .day, in: .month, for: monthDate)?.count ?? 30
    }

    private var leadingEmptySlots: Int {
        let weekday = cal.component(.weekday, from: monthDate) // 1 = Sun ... 7 = Sat
        return max(0, weekday - 1)
    }

    private var monthTxsByDay: [Int: [KuraTransaction]] {
        var dict: [Int: [KuraTransaction]] = [:]
        for tx in store.sortedTxs where tx.date.hasPrefix(displayMonthKey) {
            let parts = tx.date.split(separator: "-")
            if parts.count == 3, let d = Int(parts[2]) {
                dict[d, default: []].append(tx)
            }
        }
        return dict
    }

    private var monthlyBillsByDay: [Int: [KuraBill]] {
        var dict: [Int: [KuraBill]] = [:]
        for bill in store.state.bills where !bill.isYearly {
            dict[bill.dueDay, default: []].append(bill)
        }
        return dict
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Month navigation
            HStack {
                Button {
                    displayMonthKey = KuraDateHelper.monthKey(offsetBy: -1, from: displayMonthKey)
                    selectedDay = 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)

                Spacer()
                Text(KuraDateHelper.monthDisplay(displayMonthKey, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                    .font(.subheadline.weight(.bold))
                Spacer()

                Button {
                    displayMonthKey = KuraDateHelper.monthKey(offsetBy: 1, from: displayMonthKey)
                    selectedDay = 1
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)
            }

            // Weekday header
            let headers = store.isThai ? weekdaysTH : weekdaysEN
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                ForEach(headers, id: \.self) { wd in
                    Text(wd)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                ForEach(0..<leadingEmptySlots, id: \.self) { _ in
                    Color.clear.frame(height: 36)
                }

                ForEach(1...daysInMonth, id: \.self) { day in
                    let txs = monthTxsByDay[day] ?? []
                    let bills = monthlyBillsByDay[day] ?? []
                    let hasInc = txs.contains { $0.type == "income" }
                    let hasExp = txs.contains { $0.type == "expense" }
                    let hasBill = !bills.isEmpty
                    let isSelected = selectedDay == day

                    Button {
                        withAnimation(.snappy) { selectedDay = day }
                    } label: {
                        VStack(spacing: 3) {
                            Text("\(day)")
                                .font(.caption.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? .white : .primary)
                            HStack(spacing: 2.5) {
                                if hasInc { Circle().fill(.green).frame(width: 4, height: 4) }
                                if hasExp { Circle().fill(.red).frame(width: 4, height: 4) }
                                if hasBill { Circle().fill(.yellow).frame(width: 4, height: 4) }
                                if !hasInc && !hasExp && !hasBill {
                                    Color.clear.frame(width: 4, height: 4)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? store.accentColor : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Legend
            HStack(spacing: 14) {
                legendDot(color: .green, label: store.isThai ? "รายรับ" : "Income")
                legendDot(color: .red, label: store.isThai ? "รายจ่าย" : "Expense")
                legendDot(color: .yellow, label: store.isThai ? "วันครบกำหนดบิล" : "Bill Due")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            Divider()

            // Selected Day Details
            let dayTxs = monthTxsByDay[selectedDay] ?? []
            let dayBills = monthlyBillsByDay[selectedDay] ?? []

            VStack(alignment: .leading, spacing: 8) {
                Text((store.isThai ? "วันที่ " : "Day ") + "\(selectedDay) · \(KuraDateHelper.monthDisplay(displayMonthKey, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)

                if !dayBills.isEmpty {
                    ForEach(dayBills) { bill in
                        HStack {
                            Image(systemName: "bell.badge.fill")
                                .font(.caption)
                                .foregroundStyle(.yellow)
                            Text(bill.name)
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                        }
                        .padding(.vertical, 4)
                    }
                }

                if dayTxs.isEmpty && dayBills.isEmpty {
                    Text(store.isThai ? "ไม่มีรายการในวันนี้" : "No activity on this day")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(dayTxs) { tx in
                        Button {
                            onSelectTx(tx)
                        } label: {
                            HStack {
                                Circle()
                                    .fill(tx.type == "income" ? .green : (tx.type == "transfer" ? .blue : .red))
                                    .frame(width: 7, height: 7)
                                Text(tx.title)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                                Text((tx.type == "income" ? "+" : (tx.type == "expense" ? "-" : "")) + KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(tx.type == "income" ? .green : (tx.type == "transfer" ? .blue : .primary))
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .kuraCardGlass(cornerRadius: 22)
        .onAppear {
            if let monthKey, !monthKey.isEmpty {
                displayMonthKey = monthKey
            }
        }
        .onChange(of: monthKey) { _, newVal in
            if let newVal, !newVal.isEmpty {
                displayMonthKey = newVal
            }
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
        }
    }
}
