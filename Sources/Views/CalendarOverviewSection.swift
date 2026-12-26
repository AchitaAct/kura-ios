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

    private var todayMonthKey: String { KuraDateHelper.currentMonthKey() }
    private var todayDay: Int { cal.component(.day, from: Date()) }
    private var isViewingToday: Bool { displayMonthKey == todayMonthKey && selectedDay == todayDay }

    private var monthDate: Date {
        KuraDateHelper.date(from: displayMonthKey + "-01")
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
        for tx in store.sortedTxs where KuraDateHelper.monthKey(from: tx.date) == displayMonthKey {
            if let dt = KuraDateHelper.parsedDate(from: tx.date) {
                let d = cal.component(.day, from: dt)
                dict[d, default: []].append(tx)
            }
        }
        return dict
    }

    private var monthlyBillsByDay: [Int: [KuraBill]] {
        var dict: [Int: [KuraBill]] = [:]
        let maxDay = daysInMonth
        for bill in store.state.bills where !bill.isYearly {
            let clamped = min(maxDay, max(1, bill.dueDay))
            dict[clamped, default: []].append(bill)
        }
        return dict
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Month navigation + 1-tap "วันนี้" jump button
            HStack(spacing: 8) {
                Button {
                    withAnimation(.snappy) {
                        displayMonthKey = KuraDateHelper.monthKey(offsetBy: -1, from: displayMonthKey)
                        selectedDay = 1
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(store.appFont(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(KuraDateHelper.monthDisplay(displayMonthKey, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                    .font(store.appFont(size: 14, weight: .bold))

                if !isViewingToday {
                    Button {
                        withAnimation(.snappy) {
                            displayMonthKey = todayMonthKey
                            selectedDay = todayDay
                        }
                    } label: {
                        Text(store.isThai ? "วันนี้" : "Today")
                            .font(store.appFont(size: 11, weight: .bold))
                            .foregroundStyle(store.accentColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(store.accentColor.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    withAnimation(.snappy) {
                        displayMonthKey = KuraDateHelper.monthKey(offsetBy: 1, from: displayMonthKey)
                        selectedDay = 1
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(store.appFont(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                        .kuraLiquidCircle(interactive: true)
                }
                .buttonStyle(.plain)
            }

            // Weekday header + Days Grid
            let headers = store.isThai ? weekdaysTH : weekdaysEN
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                ForEach(Array(headers.enumerated()), id: \.offset) { _, wd in
                    Text(wd)
                        .font(store.appFont(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                ForEach(0..<leadingEmptySlots, id: \.self) { _ in
                    Color.clear.frame(height: 40)
                }

                ForEach(1...daysInMonth, id: \.self) { day in
                    let txs = monthTxsByDay[day] ?? []
                    let bills = monthlyBillsByDay[day] ?? []
                    let hasInc = txs.contains { $0.type == "income" }
                    let hasExp = txs.contains { $0.type == "expense" }
                    let hasBill = !bills.isEmpty
                    let isToday = (displayMonthKey == todayMonthKey && day == todayDay)
                    let isSelected = (selectedDay == day)

                    Button {
                        withAnimation(.snappy) { selectedDay = day }
                    } label: {
                        VStack(spacing: 3) {
                            ZStack {
                                if isToday {
                                    Circle()
                                        .fill(store.accentColor)
                                        .frame(width: 28, height: 28)
                                } else if isSelected {
                                    Circle()
                                        .fill(store.accentColor.opacity(0.14))
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(store.accentColor, lineWidth: 1.5)
                                        )
                                }
                                Text("\(day)")
                                    .font(.caption.weight(isToday || isSelected ? .bold : .medium))
                                    .foregroundStyle(isToday ? Color.white : (isSelected ? store.accentColor : Color.primary))
                            }

                            HStack(spacing: 2.5) {
                                if hasInc { Circle().fill(Color.green).frame(width: 4, height: 4) }
                                if hasExp { Circle().fill(Color.red).frame(width: 4, height: 4) }
                                if hasBill { Circle().fill(Color.orange).frame(width: 4, height: 4) }
                                if !hasInc && !hasExp && !hasBill {
                                    Color.clear.frame(width: 4, height: 4)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            // Legend
            HStack(spacing: 14) {
                legendDot(color: .green, label: store.isThai ? "รายรับ" : "Income")
                legendDot(color: .red, label: store.isThai ? "รายจ่าย" : "Expense")
                legendDot(color: .orange, label: store.isThai ? "วันครบกำหนดบิล" : "Bill Due")
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(store.accentColor).frame(width: 7, height: 7)
                    Text(store.isThai ? "วันนี้" : "Today")
                }
            }
            .font(store.appFont(size: 11, weight: .regular))
            .foregroundStyle(.secondary)

            Divider()

            // Selected Day Details
            let dayTxs = monthTxsByDay[selectedDay] ?? []
            let dayBills = monthlyBillsByDay[selectedDay] ?? []

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text((store.isThai ? "วันที่ " : "Day ") + "\(selectedDay) · \(KuraDateHelper.monthDisplay(displayMonthKey, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))")
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                    if displayMonthKey == todayMonthKey && selectedDay == todayDay {
                        Text(store.isThai ? "วันนี้" : "Today")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(store.accentColor, in: Capsule())
                    }
                }

                if !dayBills.isEmpty {
                    ForEach(dayBills) { bill in
                        HStack {
                            Image(systemName: "bell.badge.fill")
                                .font(store.appFont(size: 12, weight: .regular))
                                .foregroundStyle(.orange)
                            Text(bill.name)
                                .font(store.appFont(size: 12, weight: .semibold))
                            Spacer()
                            Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(store.appFont(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.orange)
                        }
                        .padding(.vertical, 4)
                    }
                }

                if dayTxs.isEmpty && dayBills.isEmpty {
                    Text(store.isThai ? "ไม่มีรายการในวันนี้" : "No activity on this day")
                        .font(store.appFont(size: 12, weight: .regular))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(dayTxs) { tx in
                        Button {
                            onSelectTx(tx)
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(tx.type == "income" ? Color.green : (tx.type == "transfer" ? Color.blue : Color.red))
                                    .frame(width: 7, height: 7)
                                Text(tx.title)
                                    .font(store.appFont(size: 14, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                HStack(spacing: 6) {
                                    Text((tx.type == "income" ? "+" : (tx.type == "expense" ? "-" : "")) + KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(store.appFont(size: 14, weight: .semibold))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .foregroundStyle(tx.type == "income" ? Color.green : (tx.type == "transfer" ? Color.blue : Color.primary))
                                    KuraChevron()
                                }
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .kuraCardGlass(cornerRadius: 20)
        .onAppear {
            if let monthKey, !monthKey.isEmpty {
                displayMonthKey = monthKey
                if selectedDay > daysInMonth {
                    selectedDay = daysInMonth
                }
            }
        }
        .onChange(of: displayMonthKey) { _, _ in
            if selectedDay > daysInMonth { selectedDay = daysInMonth }
        }
        .onChange(of: monthKey) { _, newVal in
            if let newVal, !newVal.isEmpty {
                displayMonthKey = newVal
                if selectedDay > daysInMonth {
                    selectedDay = daysInMonth
                }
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
