import SwiftUI

struct PlanView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    /// Exact Kura Web v4 order: 0 = บิล, 1 = ช้อปปิ้ง, 2 = หนี้สิน, 3 = ประวัติ
    @Binding var section: Int

    // Filters
    @State private var billFilter: String = "all" // "all" | "monthly" | "yearly" | "other"
    @State private var shoppingFilter: String = "all"
    @State private var debtFilter: String = "all" // "all" | "owe" | "installment" | "owed" | "settled"

    // Sheets & Alerts
    @State private var showAddBill: Bool = false
    @State private var editingBill: KuraBill? = nil
    @State private var payingBill: KuraBill? = nil
    @State private var showResetBillsConfirm: Bool = false

    @State private var showAddShopping: Bool = false
    @State private var editingShopping: KuraShoppingItem? = nil
    @State private var buyingShoppingItem: KuraShoppingItem? = nil

    @State private var showAddDebt: Bool = false
    @State private var quickActionDebt: KuraDebt? = nil
    @State private var editingDebt: KuraDebt? = nil

    @State private var showAddHistory: Bool = false
    @State private var editingHistory: KuraPurchaseHistory? = nil

    var body: some View {
        ZStack(alignment: .top) {
            KuraAmbientBackdrop()

            VStack(spacing: 0) {
                KuraTopHeaderBar(
                    subtitle: store.isThai ? "วางแผน" : "Plan",
                    primaryTitle: store.isThai ? "เพิ่ม" : "Add",
                    primaryIcon: "plus",
                    onPrimaryAction: {
                        switch section {
                        case 0: showAddBill = true
                        case 1: showAddShopping = true
                        case 2: showAddDebt = true
                        default: showAddHistory = true
                        }
                    }
                )

                KuraSegmentedPill(
                    selection: $section,
                    items: [
                        (0, store.isThai ? "บิล" : "Bills", nil),
                        (1, store.isThai ? "ช้อปปิ้ง" : "Shop", nil),
                        (2, store.isThai ? "หนี้สิน" : "Debts", nil),
                        (3, store.isThai ? "ประวัติ" : "History", nil)
                    ]
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        switch section {
                        case 0: billsSection
                        case 1: shoppingSection
                        case 2: debtsSection
                        default: historySection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
            }
        }
        // Bill Sheets
        .sheet(isPresented: $showAddBill) {
            BillEditorSheet().environmentObject(store)
        }
        .sheet(item: $editingBill) { bill in
            BillEditorSheet(editing: bill).environmentObject(store)
        }
        .confirmationDialog(
            store.isThai ? "ยืนยันการจ่ายบิล" : "Confirm Bill Payment",
            isPresented: Binding(get: { payingBill != nil }, set: { if !$0 { payingBill = nil } }),
            titleVisibility: .visible
        ) {
            if let bill = payingBill {
                Button(store.isThai ? "จ่าย \(bill.name) (\(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: false)))" : "Pay \(bill.name)") {
                    store.markBillPaid(id: bill.id)
                    payingBill = nil
                }
            }
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { payingBill = nil }
        }
        .alert(store.isThai ? "รีเซ็ตบิลรายเดือนทั้งหมด?" : "Reset all monthly bills?", isPresented: $showResetBillsConfirm) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
            Button(store.isThai ? "รีเซ็ต" : "Reset", role: .destructive) {
                store.resetMonthlyBills()
            }
        }
        // Shopping Sheets
        .sheet(isPresented: $showAddShopping) {
            ShoppingEditorSheet().environmentObject(store)
        }
        .sheet(item: $editingShopping) { item in
            ShoppingEditorSheet(editing: item).environmentObject(store)
        }
        .sheet(item: $buyingShoppingItem) { item in
            ShoppingBoughtConfirmSheet(item: item)
                .environmentObject(store)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        // Debt Sheets
        .sheet(isPresented: $showAddDebt) {
            DebtEditorSheet().environmentObject(store)
        }
        .sheet(item: $editingDebt) { debt in
            DebtEditorSheet(editing: debt).environmentObject(store)
        }
        .sheet(item: $quickActionDebt) { debt in
            DebtQuickActionSheet(
                debtId: debt.id,
                onOpenEdit: {
                    quickActionDebt = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        editingDebt = store.state.debts.first(where: { $0.id == debt.id }) ?? debt
                    }
                }
            )
            .environmentObject(store)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        // History Sheets
        .sheet(isPresented: $showAddHistory) {
            PurchaseHistoryEditorSheet().environmentObject(store)
        }
        .sheet(item: $editingHistory) { hist in
            PurchaseHistoryEditorSheet(editing: hist).environmentObject(store)
        }
    }

    // MARK: - 0. Bills Section

    private var filteredBills: [KuraBill] {
        store.state.bills.filter { b in
            switch billFilter {
            case "monthly": return !b.isYearly && !b.isOtherCycle
            case "yearly": return b.isYearly
            case "other": return b.isOtherCycle
            default: return true
            }
        }.sorted { $0.dueDay < $1.dueDay }
    }

    private var billsSection: some View {
        let curMonth = KuraDateHelper.currentMonthKey()
        return VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    planFilterChip(active: billFilter == "all", title: store.isThai ? "ทั้งหมด" : "All") { billFilter = "all" }
                    planFilterChip(active: billFilter == "monthly", title: store.isThai ? "รายเดือน" : "Monthly") { billFilter = "monthly" }
                    planFilterChip(active: billFilter == "yearly", title: store.isThai ? "รายปี" : "Yearly") { billFilter = "yearly" }
                    planFilterChip(active: billFilter == "other", title: store.isThai ? "รอบอื่นๆ" : "Other") { billFilter = "other" }

                    Button {
                        showResetBillsConfirm = true
                    } label: {
                        Label(store.isThai ? "รีเซ็ตบิลต้นเดือน" : "Reset Month", systemImage: "arrow.counterclockwise")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .kuraLiquidCapsule(tint: Color.orange.opacity(0.14), interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }

            if filteredBills.isEmpty {
                emptyPlanCard(store.isThai ? "ยังไม่มีรายการบิลในหมวดนี้" : "No bills in this category")
            } else {
                ForEach(filteredBills) { bill in
                    let isPaid = bill.lastPaidMonth == curMonth
                    HStack(spacing: 10) {
                        Button {
                            editingBill = bill
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(bill.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if isPaid {
                                        Text(store.isThai ? "จ่ายแล้ว" : "Paid")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.green, in: Capsule())
                                    }
                                }
                                Text((bill.dueText ?? (store.isThai ? "ทุกวันที่ \(bill.dueDay)" : "Day \(bill.dueDay)")) + " · " + store.pocketName(for: bill.pocketId))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()

                        if !isPaid {
                            Button {
                                payingBill = bill
                            } label: {
                                Text(store.isThai ? "จ่าย" : "Pay")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .kuraLiquidCapsule(tint: .green, interactive: true)
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            editingBill = bill
                        } label: {
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)

                        Button(role: .destructive) {
                            store.deleteBill(id: bill.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(.red.opacity(0.8))
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(13)
                    .kuraCardGlass(cornerRadius: 18, tint: isPaid ? Color.green.opacity(0.05) : nil)
                }
            }
        }
    }

    // MARK: - 1. Shopping Section

    private var shoppingCategories: [String] {
        var seen = Set<String>()
        var res: [String] = []
        for item in store.state.shopping {
            for candidate in [item.phase, item.category] {
                if let c = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty, !seen.contains(c) {
                    seen.insert(c)
                    res.append(c)
                }
            }
        }
        return res
    }

    private var filteredShopping: [KuraShoppingItem] {
        store.state.shopping.filter { item in
            if shoppingFilter == "all" { return true }
            return item.phase == shoppingFilter || item.category == shoppingFilter
        }
    }

    private var shoppingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !shoppingCategories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        planFilterChip(active: shoppingFilter == "all", title: store.isThai ? "ทั้งหมด" : "All") { shoppingFilter = "all" }
                        ForEach(shoppingCategories, id: \.self) { cat in
                            planFilterChip(active: shoppingFilter == cat, title: cat) { shoppingFilter = cat }
                        }
                    }
                }
            }

            if filteredShopping.isEmpty {
                emptyPlanCard(store.isThai ? "ยังไม่มีรายการของอยากได้" : "No shopping items yet")
            } else {
                ForEach(filteredShopping) { item in
                    HStack(spacing: 10) {
                        Button {
                            if item.bought {
                                store.toggleShoppingBought(id: item.id, recordTransaction: false)
                            } else {
                                buyingShoppingItem = item
                            }
                        } label: {
                            Image(systemName: item.bought ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(item.bought ? .green : .secondary)
                        }
                        .buttonStyle(.plain)

                        Button {
                            editingShopping = item
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.name)
                                        .font(.subheadline.weight(.semibold))
                                        .strikethrough(item.bought)
                                        .foregroundStyle(item.bought ? .secondary : .primary)
                                        .lineLimit(1)
                                    if let prio = item.priority, !prio.isEmpty {
                                        Text(prio)
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(store.accentColor)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(store.accentColor.opacity(0.15), in: Capsule())
                                    }
                                }
                                HStack(spacing: 6) {
                                    if let cat = item.category, !cat.isEmpty { Text(cat) }
                                    if let ph = item.phase, !ph.isEmpty { Text("· \(ph)") }
                                    if let note = item.note, !note.isEmpty { Text("· \(note)").lineLimit(1) }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Text(KuraDateHelper.formatMoney(item.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()

                        if !item.bought {
                            Button {
                                buyingShoppingItem = item
                            } label: {
                                Text(store.isThai ? "ซื้อแล้ว" : "Bought")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .kuraLiquidCapsule(tint: store.accentColor, interactive: true)
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            editingShopping = item
                        } label: {
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)

                        Button(role: .destructive) {
                            store.deleteShoppingItem(id: item.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(.red.opacity(0.8))
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(13)
                    .kuraCardGlass(cornerRadius: 18)
                }
            }
        }
    }

    // MARK: - 2. Debts Section (5 Filters + Quick Debt Action Sheet)

    private var filteredDebts: [KuraDebt] {
        store.state.debts.filter { d in
            switch debtFilter {
            case "owe": return !d.isSettled && d.direction != "receivable" && !d.isInstallment
            case "installment": return !d.isSettled && d.isInstallment
            case "owed": return !d.isSettled && d.direction == "receivable"
            case "settled": return d.isSettled
            default: return true
            }
        }
    }

    private var debtsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 5 Exact Kura v4 Debt Filters
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    planFilterChip(active: debtFilter == "all", title: store.isThai ? "ทั้งหมด" : "All") { debtFilter = "all" }
                    planFilterChip(active: debtFilter == "owe", title: store.isThai ? "หนี้ค้างจ่าย" : "Owe") { debtFilter = "owe" }
                    planFilterChip(active: debtFilter == "installment", title: store.isThai ? "ผ่อนชำระ" : "Installment") { debtFilter = "installment" }
                    planFilterChip(active: debtFilter == "owed", title: store.isThai ? "รอรับคืน" : "Receivable") { debtFilter = "owed" }
                    planFilterChip(active: debtFilter == "settled", title: store.isThai ? "ปิดยอดแล้ว" : "Settled") { debtFilter = "settled" }
                }
            }

            if filteredDebts.isEmpty {
                emptyPlanCard(store.isThai ? "ไม่มีรายการหนี้สินในหมวดนี้" : "No debts in this filter")
            } else {
                ForEach(filteredDebts) { debt in
                    let isOwed = debt.direction == "receivable"
                    let accent: Color = debt.isSettled ? .secondary : (isOwed ? .green : .red)
                    let progress = debt.amount > 0 ? min(1.0, max(0.0, debt.paid / debt.amount)) : 1.0

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Button {
                                quickActionDebt = debt
                            } label: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(accent.opacity(0.18))
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Image(systemName: debt.isSettled ? "checkmark" : (isOwed ? "arrow.down.left" : "arrow.up.right"))
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(accent)
                                        )
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(debt.name)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            if debt.isInstallment {
                                                Text(store.isThai ? "ผ่อนชำระ" : "Installment")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(.orange)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.orange.opacity(0.16), in: Capsule())
                                            }
                                        }
                                        Text(debt.isSettled
                                             ? (store.isThai ? "ปิดยอดเรียบร้อย" : "Settled")
                                             : (isOwed ? (store.isThai ? "รอรับคืน" : "Receivable") : (store.isThai ? "หนี้ค้างจ่าย" : "Payable")))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                            .font(.subheadline.weight(.bold))
                                            .monospacedDigit()
                                            .foregroundStyle(accent)
                                        Text("/ " + KuraDateHelper.formatMoney(debt.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                editingDebt = debt
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)

                            Button(role: .destructive) {
                                store.deleteDebt(id: debt.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(.red.opacity(0.8))
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                        }

                        ProgressView(value: progress)
                            .tint(accent)
                    }
                    .padding(13)
                    .kuraCardGlass(cornerRadius: 18, tint: accent.opacity(0.05))
                }
            }
        }
    }

    // MARK: - 3. Purchase History Section

    private var historySection: some View {
        let totalBuy = store.state.purchaseHistory.reduce(0) { $0 + $1.price }
        let totalSell = store.state.purchaseHistory.reduce(0) { $0 + ($1.sellPrice ?? 0) }
        let netCost = totalBuy - totalSell

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                historyKPI(title: store.isThai ? "ยอดซื้อรวม" : "Bought", val: totalBuy, color: .primary)
                historyKPI(title: store.isThai ? "ขายต่อได้" : "Sold", val: totalSell, color: .green)
                historyKPI(title: store.isThai ? "ต้นทุนสุทธิ" : "Net", val: netCost, color: store.accentColor)
            }

            if store.state.purchaseHistory.isEmpty {
                emptyPlanCard(store.isThai ? "ยังไม่มีประวัติการซื้อ-ขาย" : "No purchase history yet")
            } else {
                ForEach(store.state.purchaseHistory) { item in
                    HStack(spacing: 10) {
                        Button {
                            editingHistory = item
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    Text(KuraDateHelper.displayDateHeader(item.date, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                                    if let pay = item.paymentStatus, !pay.isEmpty {
                                        Text(pay)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(.green)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.green.opacity(0.14), in: Capsule())
                                    }
                                    if let del = item.deliveryStatus, !del.isEmpty {
                                        Text(del)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(.blue)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.blue.opacity(0.14), in: Capsule())
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .trailing, spacing: 1) {
                            Text(KuraDateHelper.formatMoney(item.price, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            if let sell = item.sellPrice, sell > 0 {
                                Text("+" + KuraDateHelper.formatMoney(sell, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                        }

                        Button {
                            editingHistory = item
                        } label: {
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)

                        Button(role: .destructive) {
                            store.deletePurchaseHistory(id: item.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(.red.opacity(0.8))
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(13)
                    .kuraCardGlass(cornerRadius: 18)
                }
            }
        }
    }

    private func historyKPI(title: String, val: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(val, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kuraCardGlass(cornerRadius: 16)
    }

    private func planFilterChip(active: Bool, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(active ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .kuraLiquidCapsule(tint: active ? store.accentColor : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func emptyPlanCard(_ msg: String) -> some View {
        Text(msg)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(28)
            .kuraCardGlass(cornerRadius: 20)
    }
}

// MARK: - Kura v4 Shopping "Bought" 2-Checkbox Confirmation Sheet

struct ShoppingBoughtConfirmSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    let item: KuraShoppingItem
    @State private var addToHistory: Bool = true
    @State private var deductFromPocket: Bool = true
    @State private var pocketId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(item.name).font(.headline)
                        Spacer()
                        Text(KuraDateHelper.formatMoney(item.amount, hideDecimals: store.state.hideDecimals, masked: false))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(store.accentColor)
                    }
                }

                Section(store.isThai ? "ตัวเลือกเมื่อซื้อแล้ว" : "Purchase Options") {
                    Toggle(store.isThai ? "บันทึกลงประวัติการซื้อ" : "Add to Purchase History", isOn: $addToHistory)
                    Toggle(store.isThai ? "หักเงินจากกระเป๋าเงิน" : "Deduct from Pocket", isOn: $deductFromPocket)
                    if deductFromPocket {
                        Picker(store.isThai ? "เลือกกระเป๋าเงิน" : "Pocket", selection: $pocketId) {
                            ForEach(store.state.pockets) { p in
                                Text(p.name).tag(p.id)
                            }
                        }
                    }
                }
            }
            .navigationTitle(store.isThai ? "ยืนยันว่าซื้อแล้ว" : "Mark as Bought")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "ยืนยัน" : "Confirm") {
                        store.completeShoppingItem(
                            id: item.id,
                            addToHistory: addToHistory,
                            deductFromPocket: deductFromPocket,
                            pocketId: pocketId.isEmpty ? nil : pocketId
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                pocketId = item.pocketId ?? store.state.pockets.first?.id ?? ""
            }
        }
    }
}

// MARK: - Kura v4 Debt Quick Action Sheet (Green Pay / Red Add / Pocket Checkbox / Reopen)

struct DebtQuickActionSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    let debtId: String
    var onOpenEdit: () -> Void

    @State private var amountText: String = ""
    @State private var affectPocket: Bool = true
    @State private var pocketId: String = ""

    private var debt: KuraDebt? {
        store.state.debts.first(where: { $0.id == debtId })
    }

    var body: some View {
        NavigationStack {
            if let debt {
                let isOwed = debt.direction == "receivable"
                Form {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(debt.name).font(.headline)
                                Text(isOwed
                                     ? (store.isThai ? "ยอดรอรับคืนคงเหลือ" : "Remaining receivable")
                                     : (store.isThai ? "ยอดหนี้คงเหลือ" : "Remaining balance"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: false))
                                .font(.title3.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(isOwed ? .green : .red)
                        }
                    }

                    if debt.isSettled {
                        Section {
                            Button {
                                store.reopenDebt(id: debt.id)
                                dismiss()
                            } label: {
                                Label(store.isThai ? "เปิดยอดหนี้นี้อีกครั้ง" : "Reopen Debt", systemImage: "arrow.uturn.backward.circle.fill")
                                    .foregroundStyle(.orange)
                            }
                        }
                    } else {
                        Section(store.isThai ? "ทำรายการด่วน" : "Quick Action") {
                            TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(.title3.weight(.bold))

                            Toggle(store.isThai ? "บันทึกผลกระทบกับกระเป๋าเงินด้วย" : "Also update pocket balance", isOn: $affectPocket)
                            if affectPocket {
                                Picker(store.isThai ? "กระเป๋าเงิน" : "Pocket", selection: $pocketId) {
                                    ForEach(store.state.pockets) { p in
                                        Text(p.name).tag(p.id)
                                    }
                                }
                            }

                            Button {
                                let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? debt.remaining
                                if amt > 0 {
                                    store.recordDebtPayment(id: debt.id, paymentAmount: amt, pocketId: pocketId.isEmpty ? nil : pocketId, affectPocket: affectPocket)
                                    dismiss()
                                }
                            } label: {
                                Label(
                                    isOwed ? (store.isThai ? "รับเงินคืน" : "Receive Payment") : (store.isThai ? "จ่ายคืนหนี้" : "Pay Debt"),
                                    systemImage: "checkmark.circle.fill"
                                )
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.green, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            Button {
                                let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                                if amt > 0 {
                                    store.addDebtAmount(id: debt.id, addedAmount: amt, affectPocket: affectPocket, pocketId: pocketId.isEmpty ? nil : pocketId)
                                    dismiss()
                                }
                            } label: {
                                Label(
                                    isOwed ? (store.isThai ? "+ ให้ยืมเพิ่ม" : "+ Lend More") : (store.isThai ? "+ เพิ่มยอดหนี้" : "+ Add Debt"),
                                    systemImage: "plus.circle.fill"
                                )
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.red, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled((Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                        }
                    }

                    Section {
                        Button {
                            onOpenEdit()
                        } label: {
                            Label(store.isThai ? "แก้ไขรายละเอียดหนี้สิน" : "Edit Debt Details", systemImage: "pencil")
                        }
                    }
                }
                .navigationTitle(store.isThai ? "จัดการหนี้สินด่วน" : "Debt Quick Action")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(store.isThai ? "ปิด" : "Close") { dismiss() }
                    }
                }
                .onAppear {
                    pocketId = debt.pocketId ?? store.state.pockets.first?.id ?? ""
                    amountText = debt.remaining > 0 ? String(format: "%.0f", debt.remaining) : ""
                }
            }
        }
    }
}

// MARK: - Editors for Bills, Shopping, Debts, Purchase History

struct BillEditorSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraBill? = nil

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var dueDay: Int = 1
    @State private var dueText: String = ""
    @State private var cycle: String = "monthly"
    @State private var pocketId: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อบิล (เช่น ค่าเน็ต, Netflix)" : "Bill name", text: $name)
                TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                Picker(store.isThai ? "รอบบิล" : "Cycle", selection: $cycle) {
                    Text(store.isThai ? "รายเดือน" : "Monthly").tag("monthly")
                    Text(store.isThai ? "รายปี" : "Yearly").tag("yearly")
                    Text(store.isThai ? "รอบอื่นๆ" : "Other").tag("other")
                }
                .pickerStyle(.segmented)
                Stepper(store.isThai ? "วันครบกำหนด: วันที่ \(dueDay)" : "Due Day: \(dueDay)", value: $dueDay, in: 1...31)
                TextField(store.isThai ? "ข้อความรอบกำหนด (เช่น 15 ต.ค.)" : "Due label (optional)", text: $dueText)
                Picker(store.isThai ? "หักจากกระเป๋า" : "Pocket", selection: $pocketId) {
                    ForEach(store.state.pockets) { p in Text(p.name).tag(p.id) }
                }
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)
            }
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มบิลใหม่" : "New Bill") : (store.isThai ? "แก้ไขบิล" : "Edit Bill"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        if let editing {
                            store.updateBill(id: editing.id, name: name, amount: amt, dueDay: dueDay, dueText: dueText, cycle: cycle, pocketId: pocketId, note: note)
                        } else {
                            store.addBill(name: name, amount: amt, dueDay: dueDay, dueText: dueText, cycle: cycle, pocketId: pocketId, note: note)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                }
            }
            .onAppear {
                if let editing {
                    name = editing.name
                    amountText = String(format: "%.0f", editing.amount)
                    dueDay = editing.dueDay
                    dueText = editing.dueText ?? ""
                    cycle = editing.isYearly ? "yearly" : (editing.isOtherCycle ? "other" : "monthly")
                    pocketId = editing.pocketId ?? store.state.pockets.first?.id ?? ""
                    note = editing.note ?? ""
                } else {
                    pocketId = store.state.pockets.first?.id ?? ""
                }
            }
        }
    }
}

struct ShoppingEditorSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraShoppingItem? = nil

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var category: String = ""
    @State private var phase: String = ""
    @State private var priority: String = ""
    @State private var pocketId: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อสินค้าที่อยากได้" : "Item name", text: $name)
                TextField(store.isThai ? "ราคาประมาณ" : "Price", text: $amountText)
                    .keyboardType(.decimalPad)
                TextField(store.isThai ? "หมวดหมู่ (เช่น Tech, ของแต่งห้อง)" : "Category", text: $category)
                TextField(store.isThai ? "เฟส/ช่วงเวลา (เช่น Phase 1)" : "Phase", text: $phase)
                Picker(store.isThai ? "ความสำคัญ" : "Priority", selection: $priority) {
                    Text("-").tag("")
                    Text(store.isThai ? "สูง" : "High").tag(store.isThai ? "สูง" : "High")
                    Text(store.isThai ? "กลาง" : "Medium").tag(store.isThai ? "กลาง" : "Medium")
                    Text(store.isThai ? "ต่ำ" : "Low").tag(store.isThai ? "ต่ำ" : "Low")
                }
                .pickerStyle(.segmented)
                Picker(store.isThai ? "กระเป๋าเงิน" : "Pocket", selection: $pocketId) {
                    ForEach(store.state.pockets) { p in Text(p.name).tag(p.id) }
                }
                TextField(store.isThai ? "รายละเอียด / สเปก" : "Spec / Note", text: $note)
            }
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มของอยากได้" : "New Shopping Item") : (store.isThai ? "แก้ไขรายการช้อปปิ้ง" : "Edit Item"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        if let editing {
                            store.updateShoppingItem(id: editing.id, name: name, amount: amt, pocketId: pocketId, note: note, category: category, phase: phase, priority: priority)
                        } else {
                            store.addShoppingItem(name: name, amount: amt, pocketId: pocketId, note: note, category: category, phase: phase, priority: priority)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let editing {
                    name = editing.name
                    amountText = String(format: "%.0f", editing.amount)
                    category = editing.category ?? ""
                    phase = editing.phase ?? ""
                    priority = editing.priority ?? ""
                    pocketId = editing.pocketId ?? store.state.pockets.first?.id ?? ""
                    note = editing.note ?? ""
                } else {
                    pocketId = store.state.pockets.first?.id ?? ""
                }
            }
        }
    }
}

struct DebtEditorSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraDebt? = nil

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var kind: String = "owe" // "owe" | "installment" | "owed"
    @State private var pocketId: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อรายการ / ชื่อบุคคล" : "Debt / Person name", text: $name)
                TextField(store.isThai ? "ยอดเต็มทั้งหมด" : "Total amount", text: $amountText)
                    .keyboardType(.decimalPad)
                Picker(store.isThai ? "ประเภท" : "Type", selection: $kind) {
                    Text(store.isThai ? "หนี้ค้างจ่าย" : "Owe").tag("owe")
                    Text(store.isThai ? "ผ่อนชำระ" : "Installment").tag("installment")
                    Text(store.isThai ? "รอรับคืน" : "Receivable").tag("owed")
                }
                .pickerStyle(.segmented)
                Picker(store.isThai ? "กระเป๋าที่เกี่ยวข้อง" : "Pocket", selection: $pocketId) {
                    ForEach(store.state.pockets) { p in Text(p.name).tag(p.id) }
                }
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)
            }
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มหนี้สิน" : "New Debt") : (store.isThai ? "แก้ไขหนี้สิน" : "Edit Debt"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let dir = (kind == "owed") ? "owed" : "owe"
                        let rType = (kind == "installment") ? "installment" : (kind == "owed" ? "receivable" : "owe")
                        if let editing {
                            store.updateDebt(id: editing.id, name: name, amount: amt, direction: dir, pocketId: pocketId, note: note, rawType: rType)
                        } else {
                            store.addDebt(name: name, amount: amt, direction: dir, pocketId: pocketId, note: note, rawType: rType)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                }
            }
            .onAppear {
                if let editing {
                    name = editing.name
                    amountText = String(format: "%.0f", editing.amount)
                    kind = editing.direction == "receivable" ? "owed" : (editing.isInstallment ? "installment" : "owe")
                    pocketId = editing.pocketId ?? store.state.pockets.first?.id ?? ""
                    note = editing.note ?? ""
                } else {
                    pocketId = store.state.pockets.first?.id ?? ""
                }
            }
        }
    }
}

struct PurchaseHistoryEditorSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraPurchaseHistory? = nil

    @State private var name: String = ""
    @State private var priceText: String = ""
    @State private var sellPriceText: String = ""
    @State private var date: Date = Date()
    @State private var category: String = ""
    @State private var paymentStatus: String = ""
    @State private var deliveryStatus: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อสินค้า" : "Item name", text: $name)
                TextField(store.isThai ? "ราคาซื้อ" : "Buy price", text: $priceText)
                    .keyboardType(.decimalPad)
                TextField(store.isThai ? "ราคาขายต่อ (ถ้าขายแล้ว)" : "Sell price (optional)", text: $sellPriceText)
                    .keyboardType(.decimalPad)
                DatePicker(store.isThai ? "วันที่ซื้อ" : "Date", selection: $date, displayedComponents: .date)
                TextField(store.isThai ? "หมวดหมู่" : "Category", text: $category)
                Picker(store.isThai ? "สถานะการจ่ายเงิน" : "Payment Status", selection: $paymentStatus) {
                    Text("-").tag("")
                    Text(store.isThai ? "จ่ายแล้ว" : "Paid").tag(store.isThai ? "จ่ายแล้ว" : "Paid")
                    Text(store.isThai ? "มัดจำ" : "Deposit").tag(store.isThai ? "มัดจำ" : "Deposit")
                    Text(store.isThai ? "ค้างจ่าย" : "Unpaid").tag(store.isThai ? "ค้างจ่าย" : "Unpaid")
                }
                Picker(store.isThai ? "สถานะจัดส่ง" : "Delivery Status", selection: $deliveryStatus) {
                    Text("-").tag("")
                    Text(store.isThai ? "ได้รับแล้ว" : "Delivered").tag(store.isThai ? "ได้รับแล้ว" : "Delivered")
                    Text(store.isThai ? "กำลังส่ง" : "Shipping").tag(store.isThai ? "กำลังส่ง" : "Shipping")
                    Text(store.isThai ? "พรีออเดอร์" : "Pre-order").tag(store.isThai ? "พรีออเดอร์" : "Pre-order")
                }
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)
            }
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มประวัติการซื้อ" : "New Purchase Record") : (store.isThai ? "แก้ไขประวัติการซื้อ" : "Edit Record"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let p = Double(priceText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let sp = Double(sellPriceText.replacingOccurrences(of: ",", with: ""))
                        let pay = paymentStatus.isEmpty ? nil : paymentStatus
                        let del = deliveryStatus.isEmpty ? nil : deliveryStatus
                        if let editing {
                            store.updatePurchaseHistory(id: editing.id, name: name, price: p, sellPrice: sp, date: date, category: category, note: note, paymentStatus: pay, deliveryStatus: del)
                        } else {
                            store.addPurchaseHistory(name: name, price: p, sellPrice: sp, date: date, category: category, note: note, paymentStatus: pay, deliveryStatus: del)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let editing {
                    name = editing.name
                    priceText = String(format: "%.0f", editing.price)
                    sellPriceText = (editing.sellPrice ?? 0) > 0 ? String(format: "%.0f", editing.sellPrice ?? 0) : ""
                    date = KuraDateHelper.date(from: editing.date)
                    category = editing.category ?? ""
                    paymentStatus = editing.paymentStatus ?? ""
                    deliveryStatus = editing.deliveryStatus ?? ""
                    note = editing.note ?? ""
                }
            }
        }
    }
}
