import SwiftUI

struct PlanView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    @State private var section: Int = 0 // 0 = Bills, 1 = Shopping, 2 = History, 3 = Debts
    @State private var showAddSheet: Bool = false
    @State private var showResetBillsAlert: Bool = false
    @State private var editingBill: KuraBill? = nil
    @State private var editingShopping: KuraShoppingItem? = nil
    @State private var editingHistory: KuraPurchaseHistory? = nil
    @State private var editingDebt: KuraDebt? = nil
    @State private var payingDebt: KuraDebt? = nil

    private var monthKey: String { KuraDateHelper.currentMonthKey() }

    private var monthlyBills: [KuraBill] {
        store.state.bills.filter { !$0.isYearly }.sorted { $0.dueDay < $1.dueDay }
    }

    private var yearlyBills: [KuraBill] {
        store.state.bills.filter { $0.isYearly }.sorted { $0.dueDay < $1.dueDay }
    }

    private var unpaidBillsTotal: Double {
        monthlyBills.filter { $0.lastPaidMonth != monthKey }.reduce(0) { $0 + $1.amount }
    }

    private var shoppingPendingTotal: Double {
        store.state.shopping.filter { !$0.bought }.reduce(0) { $0 + $1.amount }
    }

    private var purchaseHistoryTotal: Double {
        store.state.purchaseHistory.reduce(0) { $0 + $1.price }
    }

    private var debtsRemainingTotal: Double {
        store.state.debts.filter { !$0.isSettled && $0.direction != "owed" }.reduce(0) { $0 + $1.remaining }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("", selection: $section) {
                        Text(store.isThai ? "บิล" : "Bills").tag(0)
                        Text(store.isThai ? "ช้อปปิ้ง" : "Shop").tag(1)
                        Text(store.isThai ? "ประวัติซื้อ" : "History").tag(2)
                        Text(store.isThai ? "หนี้" : "Debts").tag(3)
                    }
                    .pickerStyle(.segmented)

                    summaryCard

                    if section == 0 {
                        billsContent
                    } else if section == 1 {
                        shoppingContent
                    } else if section == 2 {
                        historyContent
                    } else {
                        debtsContent
                    }
                }
                .padding(16)
            }
            .background(KuraAmbientBackdrop())
            .navigationTitle(store.isThai ? "วางแผน" : "Plan")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if section == 0 && !monthlyBills.isEmpty {
                        Button {
                            showResetBillsAlert = true
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                        }
                    }
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .tint(KuraPalette.accent)
                }
            }
            .alert(store.isThai ? "รีเซ็ตสถานะบิลรายเดือนทั้งหมด?" : "Reset all monthly bills?", isPresented: $showResetBillsAlert) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                Button(store.isThai ? "รีเซ็ต" : "Reset", role: .destructive) {
                    store.resetMonthlyBills()
                }
            } message: {
                Text(store.isThai ? "บิลรายเดือนทั้งหมดจะกลับมาเป็นสถานะ 'ยังไม่จ่าย' สำหรับรอบเดือนใหม่" : "All monthly bills will be marked unpaid for the new month.")
            }
            .sheet(isPresented: $showAddSheet) {
                PlanAddSheet(section: section)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $editingBill) { bill in
                BillEditSheet(bill: bill)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $editingShopping) { item in
                ShoppingEditSheet(item: item)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $editingHistory) { item in
                HistoryEditSheet(item: item)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $editingDebt) { debt in
                DebtEditSheet(debt: debt)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $payingDebt) { debt in
                DebtPaySheet(debt: debt)
                    .environmentObject(store)
                    .presentationDetents([.medium])
            }
        }
    }

    private var summaryCard: some View {
        let label: String
        let value: Double
        let accent: Color
        if section == 0 {
            label = store.isThai ? "บิลรายเดือนค้างชำระเดือนนี้" : "Unpaid Monthly Bills"
            value = unpaidBillsTotal
            accent = .orange
        } else if section == 1 {
            label = store.isThai ? "ยอดรายการรอซื้อ" : "Pending Shopping Total"
            value = shoppingPendingTotal
            accent = .purple
        } else if section == 2 {
            label = store.isThai ? "ยอดประวัติการซื้อทั้งหมด (\(store.state.purchaseHistory.count) รายการ)" : "Purchase History Total (\(store.state.purchaseHistory.count))"
            value = purchaseHistoryTotal
            accent = .cyan
        } else {
            label = store.isThai ? "ยอดหนี้คงเหลือที่ต้องคืน" : "Remaining Debt to Pay"
            value = debtsRemainingTotal
            accent = .red
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(value, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(accent)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kuraLiquidGlass(cornerRadius: 22, tint: accent.opacity(0.08), interactive: false)
    }

    // MARK: - Section 0: Bills (Monthly + Yearly)

    @ViewBuilder
    private var billsContent: some View {
        if store.state.bills.isEmpty {
            emptyState(icon: "doc.text", text: store.isThai ? "ยังไม่มีบิลประจำเดือน กด + เพื่อเพิ่ม" : "No bills yet. Tap + to add.")
        } else {
            if !monthlyBills.isEmpty {
                HStack {
                    Text(store.isThai ? "บิลรายเดือน (\(monthlyBills.count))" : "Monthly Bills (\(monthlyBills.count))")
                        .font(.headline)
                    Spacer()
                    let paidCount = monthlyBills.filter { $0.lastPaidMonth == monthKey }.count
                    Text("\(paidCount)/\(monthlyBills.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(monthlyBills) { bill in
                    billRow(bill)
                }
            }

            if !yearlyBills.isEmpty {
                HStack {
                    Text(store.isThai ? "บิลรายปี (\(yearlyBills.count))" : "Yearly Bills (\(yearlyBills.count))")
                        .font(.headline)
                    Spacer()
                    let yTotal = yearlyBills.reduce(0) { $0 + $1.amount }
                    Text(KuraDateHelper.formatMoney(yTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 6)
                ForEach(yearlyBills) { bill in
                    billRow(bill)
                }
            }
        }
    }

    private func billRow(_ bill: KuraBill) -> some View {
        let isPaid = bill.lastPaidMonth == monthKey
        return Button {
            editingBill = bill
        } label: {
            HStack(spacing: 12) {
                VStack(spacing: 2) {
                    if bill.isYearly {
                        Image(systemName: "calendar.badge.clock")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.cyan)
                        Text(store.isThai ? "รายปี" : "Yr")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(bill.dueDay)")
                            .font(.headline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        Text(store.isThai ? "วันที่" : "Day")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 46, height: 46)
                .background(Color(hex: bill.color ?? (bill.isYearly ? "#06B6D4" : "#F59E0B")).opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(bill.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    let sub = (bill.dueText?.isEmpty == false ? bill.dueText! + " · " : "") + store.pocketName(for: bill.pocketId)
                    Text(sub)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    if isPaid {
                        Label(store.isThai ? "จ่ายแล้ว" : "Paid", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                    } else {
                        Button {
                            store.markBillPaid(id: bill.id)
                        } label: {
                            Text(store.isThai ? "จ่ายบิล" : "Pay")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(KuraPalette.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                editingBill = bill
            } label: {
                Label(store.isThai ? "แก้ไขบิล" : "Edit", systemImage: "pencil")
            }
            Button(role: .destructive) {
                store.deleteBill(id: bill.id)
            } label: {
                Label(store.isThai ? "ลบบิล" : "Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Section 1: Shopping

    @ViewBuilder
    private var shoppingContent: some View {
        if store.state.shopping.isEmpty {
            emptyState(icon: "cart", text: store.isThai ? "ยังไม่มีรายการช้อปปิ้ง กด + เพื่อเพิ่ม" : "No shopping items yet. Tap + to add.")
        } else {
            ForEach(store.state.shopping) { item in
                HStack(spacing: 12) {
                    Button {
                        store.toggleShoppingBought(id: item.id, recordTransaction: false)
                    } label: {
                        Image(systemName: item.bought ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(item.bought ? .green : .secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        editingShopping = item
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                    .strikethrough(item.bought)
                                    .foregroundStyle(item.bought ? .secondary : .primary)
                                let meta = [item.category, store.pocketName(for: item.pocketId)].compactMap { ($0?.isEmpty ?? true) || $0 == "-" ? nil : $0 }.joined(separator: " · ")
                                if !meta.isEmpty {
                                    Text(meta)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(KuraDateHelper.formatMoney(item.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(item.bought ? .secondary : .primary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                .contextMenu {
                    Button {
                        editingShopping = item
                    } label: {
                        Label(store.isThai ? "แก้ไขรายการ" : "Edit", systemImage: "pencil")
                    }
                    if !item.bought && item.amount > 0 {
                        Button {
                            store.toggleShoppingBought(id: item.id, recordTransaction: true)
                        } label: {
                            Label(store.isThai ? "ซื้อแล้ว + หักกระเป๋า + เก็บประวัติ" : "Bought & Deduct", systemImage: "creditcard")
                        }
                    }
                    Button(role: .destructive) {
                        store.deleteShoppingItem(id: item.id)
                    } label: {
                        Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    // MARK: - Section 2: Purchase History

    @ViewBuilder
    private var historyContent: some View {
        if store.state.purchaseHistory.isEmpty {
            emptyState(icon: "bag.badge.checkmark", text: store.isThai ? "ยังไม่มีประวัติการซื้อ กด + เพื่อบันทึกของที่ซื้อแล้ว" : "No purchase history yet. Tap + to add.")
        } else {
            ForEach(store.state.purchaseHistory.sorted { $0.date > $1.date }) { item in
                Button {
                    editingHistory = item
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "bag.fill")
                            .font(.subheadline)
                            .foregroundStyle(.cyan)
                            .frame(width: 36, height: 36)
                            .background(Color.cyan.opacity(0.16), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            let sub = item.date + ((item.category?.isEmpty == false) ? " · \(item.category!)" : "")
                            Text(sub)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(KuraDateHelper.formatMoney(item.price, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        editingHistory = item
                    } label: {
                        Label(store.isThai ? "แก้ไข" : "Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        store.deletePurchaseHistory(id: item.id)
                    } label: {
                        Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    // MARK: - Section 3: Debts (with payment history)

    @ViewBuilder
    private var debtsContent: some View {
        if store.state.debts.isEmpty {
            emptyState(icon: "arrow.left.arrow.right.circle", text: store.isThai ? "ไม่มีรายการหนี้สิน กด + เพื่อเพิ่ม" : "No debts recorded. Tap + to add.")
        } else {
            ForEach(store.state.debts) { debt in
                let ratio = debt.amount > 0 ? min(1.0, max(0.0, debt.paid / debt.amount)) : 0
                let isOwed = debt.direction == "owed"
                let relatedPayments = store.sortedTxs.filter {
                    $0.title.localizedCaseInsensitiveContains(debt.name) && ($0.note == "Debt" || $0.title.contains("คืน") || $0.title.contains("Repay") || $0.title.contains("Received"))
                }.prefix(3)

                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        editingDebt = debt
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(debt.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(isOwed ? (store.isThai ? "ลูกหนี้ (รอรับคืน)" : "Owed to you") : (store.isThai ? "เจ้าหนี้ (ต้องคืน)" : "You owe"))
                                    .font(.caption2)
                                    .foregroundStyle(isOwed ? .green : .orange)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                                Text((store.isThai ? "จาก " : "of ") + KuraDateHelper.formatMoney(debt.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    ProgressView(value: ratio).tint(debt.isSettled ? .green : (isOwed ? .mint : .orange))

                    HStack {
                        Text("\(Int(ratio * 100))%").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        if !debt.isSettled {
                            Button {
                                payingDebt = debt
                            } label: {
                                Text(isOwed ? (store.isThai ? "รับคืน" : "Receive") : (store.isThai ? "บันทึกคืน" : "Repay"))
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(KuraPalette.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        } else {
                            Label(store.isThai ? "ปิดยอดแล้ว" : "Settled", systemImage: "checkmark.seal.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }

                    if !relatedPayments.isEmpty {
                        Divider()
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.isThai ? "ประวัติชำระล่าสุด" : "Recent Payments")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(Array(relatedPayments)) { tx in
                                HStack {
                                    Text(tx.date)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(tx.title)
                                        .font(.caption2)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(.caption2.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                .contextMenu {
                    Button {
                        editingDebt = debt
                    } label: {
                        Label(store.isThai ? "แก้ไขหนี้" : "Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        store.deleteDebt(id: debt.id)
                    } label: {
                        Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 32)).foregroundStyle(.secondary)
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
    }
}

// MARK: - Add & Edit Sheets

private struct PlanAddSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    let section: Int

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var dueDay: Int = 1
    @State private var dueText: String = ""
    @State private var billCycle: String = "monthly"
    @State private var direction: String = "owe"
    @State private var category: String = ""
    @State private var note: String = ""
    @State private var date: Date = Date()
    @State private var pocketId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อรายการ" : "Name", text: $name)
                TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                if section == 0 {
                    Picker(store.isThai ? "รอบบิล" : "Cycle", selection: $billCycle) {
                        Text(store.isThai ? "รายเดือน" : "Monthly").tag("monthly")
                        Text(store.isThai ? "รายปี" : "Yearly").tag("yearly")
                    }
                    .pickerStyle(.segmented)
                    if billCycle == "monthly" {
                        Stepper((store.isThai ? "ครบกำหนดวันที่ " : "Due day ") + "\(dueDay)", value: $dueDay, in: 1...31)
                    } else {
                        TextField(store.isThai ? "วันครบกำหนด (เช่น 21 มิ.ย.)" : "Due date text", text: $dueText)
                    }
                }
                if section == 1 || section == 2 {
                    TextField(store.isThai ? "หมวดหมู่ (ถ้ามี)" : "Category", text: $category)
                }
                if section == 2 {
                    DatePicker(store.isThai ? "วันที่ซื้อ" : "Date", selection: $date, displayedComponents: .date)
                }
                if section == 3 {
                    Picker(store.isThai ? "ประเภท" : "Direction", selection: $direction) {
                        Text(store.isThai ? "ต้องคืนเขา" : "You owe").tag("owe")
                        Text(store.isThai ? "รอรับคืน" : "Owed to you").tag("owed")
                    }
                }
                if section != 2 && !store.state.pockets.isEmpty {
                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $pocketId) {
                        ForEach(store.state.pockets) { pk in
                            Text(pk.name).tag(pk.id)
                        }
                    }
                }
                TextField(store.isThai ? "หมายเหตุ (ถ้ามี)" : "Note", text: $note)
            }
            .navigationTitle(
                section == 0 ? (store.isThai ? "เพิ่มบิล" : "New Bill")
                : (section == 1 ? (store.isThai ? "เพิ่มของที่ต้องซื้อ" : "New Shopping Item")
                   : (section == 2 ? (store.isThai ? "เพิ่มประวัติการซื้อ" : "New Purchase History")
                      : (store.isThai ? "เพิ่มหนี้สิน" : "New Debt")))
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let pid = pocketId.isEmpty ? store.state.pockets.first?.id : pocketId
                        if section == 0 {
                            store.addBill(name: name, amount: amt, dueDay: dueDay, dueText: dueText, cycle: billCycle, pocketId: pid, note: note)
                        } else if section == 1 {
                            store.addShoppingItem(name: name, amount: amt, pocketId: pid, note: note, category: category)
                        } else if section == 2 {
                            store.addPurchaseHistory(name: name, price: amt, date: date, category: category, note: note)
                        } else {
                            store.addDebt(name: name, amount: amt, direction: direction, pocketId: pid, note: note)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if pocketId.isEmpty { pocketId = store.state.pockets.first?.id ?? "" }
            }
        }
    }
}

private struct BillEditSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    let bill: KuraBill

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
                TextField(store.isThai ? "ชื่อบิล" : "Bill name", text: $name)
                TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                Picker(store.isThai ? "รอบบิล" : "Cycle", selection: $cycle) {
                    Text(store.isThai ? "รายเดือน" : "Monthly").tag("monthly")
                    Text(store.isThai ? "รายปี" : "Yearly").tag("yearly")
                }
                .pickerStyle(.segmented)
                if cycle == "monthly" {
                    Stepper((store.isThai ? "ครบกำหนดวันที่ " : "Due day ") + "\(dueDay)", value: $dueDay, in: 1...31)
                } else {
                    TextField(store.isThai ? "วันครบกำหนด (เช่น 21 มิ.ย.)" : "Due date text", text: $dueText)
                }
                if !store.state.pockets.isEmpty {
                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $pocketId) {
                        ForEach(store.state.pockets) { pk in Text(pk.name).tag(pk.id) }
                    }
                }
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)
                Section {
                    Button(role: .destructive) {
                        store.deleteBill(id: bill.id)
                        dismiss()
                    } label: {
                        Label(store.isThai ? "ลบบิลนี้" : "Delete Bill", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(store.isThai ? "แก้ไขบิล" : "Edit Bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? bill.amount
                        store.updateBill(id: bill.id, name: name, amount: amt, dueDay: dueDay, dueText: dueText, cycle: cycle, pocketId: pocketId.isEmpty ? nil : pocketId, note: note)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                name = bill.name
                amountText = String(format: "%.2f", bill.amount)
                dueDay = bill.dueDay
                dueText = bill.dueText ?? ""
                cycle = bill.isYearly ? "yearly" : "monthly"
                pocketId = bill.pocketId ?? store.state.pockets.first?.id ?? ""
                note = bill.note ?? ""
            }
        }
    }
}

private struct ShoppingEditSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    let item: KuraShoppingItem

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var category: String = ""
    @State private var pocketId: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อรายการ" : "Name", text: $name)
                TextField(store.isThai ? "ราคา" : "Price", text: $amountText)
                    .keyboardType(.decimalPad)
                TextField(store.isThai ? "หมวดหมู่" : "Category", text: $category)
                if !store.state.pockets.isEmpty {
                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $pocketId) {
                        ForEach(store.state.pockets) { pk in Text(pk.name).tag(pk.id) }
                    }
                }
                TextField(store.isThai ? "สเปก / หมายเหตุ" : "Spec / Note", text: $note)
                Section {
                    Button(role: .destructive) {
                        store.deleteShoppingItem(id: item.id)
                        dismiss()
                    } label: {
                        Label(store.isThai ? "ลบรายการ" : "Delete Item", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(store.isThai ? "แก้ไขรายการช้อปปิ้ง" : "Edit Shopping")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? item.amount
                        store.updateShoppingItem(id: item.id, name: name, amount: amt, pocketId: pocketId.isEmpty ? nil : pocketId, note: note, category: category)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                name = item.name
                amountText = String(format: "%.2f", item.amount)
                category = item.category ?? ""
                pocketId = item.pocketId ?? store.state.pockets.first?.id ?? ""
                note = item.note ?? ""
            }
        }
    }
}

private struct HistoryEditSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    let item: KuraPurchaseHistory

    @State private var name: String = ""
    @State private var priceText: String = ""
    @State private var date: Date = Date()
    @State private var category: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อของที่ซื้อ" : "Item name", text: $name)
                TextField(store.isThai ? "ราคา" : "Price", text: $priceText)
                    .keyboardType(.decimalPad)
                DatePicker(store.isThai ? "วันที่ซื้อ" : "Date", selection: $date, displayedComponents: .date)
                TextField(store.isThai ? "หมวดหมู่" : "Category", text: $category)
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)
                Section {
                    Button(role: .destructive) {
                        store.deletePurchaseHistory(id: item.id)
                        dismiss()
                    } label: {
                        Label(store.isThai ? "ลบรายการนี้" : "Delete", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(store.isThai ? "แก้ไขประวัติการซื้อ" : "Edit History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let p = Double(priceText.replacingOccurrences(of: ",", with: "")) ?? item.price
                        store.updatePurchaseHistory(id: item.id, name: name, price: p, date: date, category: category, note: note)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                name = item.name
                priceText = String(format: "%.2f", item.price)
                date = KuraDateHelper.date(from: item.date)
                category = item.category ?? ""
                note = item.note ?? ""
            }
        }
    }
}

private struct DebtEditSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    let debt: KuraDebt

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var direction: String = "owe"
    @State private var pocketId: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อรายการหนี้" : "Name", text: $name)
                TextField(store.isThai ? "ยอดรวมทั้งหมด" : "Total amount", text: $amountText)
                    .keyboardType(.decimalPad)
                Picker(store.isThai ? "ประเภท" : "Direction", selection: $direction) {
                    Text(store.isThai ? "ต้องคืนเขา" : "You owe").tag("owe")
                    Text(store.isThai ? "รอรับคืน" : "Owed to you").tag("owed")
                }
                if !store.state.pockets.isEmpty {
                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $pocketId) {
                        ForEach(store.state.pockets) { pk in Text(pk.name).tag(pk.id) }
                    }
                }
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note)
                Section {
                    Button(role: .destructive) {
                        store.deleteDebt(id: debt.id)
                        dismiss()
                    } label: {
                        Label(store.isThai ? "ลบรายการหนี้" : "Delete Debt", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(store.isThai ? "แก้ไขรายการหนี้" : "Edit Debt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? debt.amount
                        store.updateDebt(id: debt.id, name: name, amount: amt, direction: direction, pocketId: pocketId.isEmpty ? nil : pocketId, note: note)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                name = debt.name
                amountText = String(format: "%.2f", debt.amount)
                direction = debt.direction ?? "owe"
                pocketId = debt.pocketId ?? store.state.pockets.first?.id ?? ""
                note = debt.note ?? ""
            }
        }
    }
}

private struct DebtPaySheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    let debt: KuraDebt

    @State private var amountText: String = ""
    @State private var pocketId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(debt.name) {
                    TextField(store.isThai ? "จำนวนที่ชำระ" : "Payment amount", text: $amountText)
                        .keyboardType(.decimalPad)
                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $pocketId) {
                        ForEach(store.state.pockets) { pk in
                            Text(pk.name).tag(pk.id)
                        }
                    }
                }
            }
            .navigationTitle(debt.direction == "owed" ? (store.isThai ? "รับคืนเงิน" : "Receive Payment") : (store.isThai ? "บันทึกการคืนหนี้" : "Repay Debt"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        store.recordDebtPayment(id: debt.id, paymentAmount: amt, pocketId: pocketId.isEmpty ? nil : pocketId)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                amountText = String(format: "%.2f", debt.remaining)
                pocketId = debt.pocketId ?? store.state.pockets.first?.id ?? ""
            }
        }
    }
}
