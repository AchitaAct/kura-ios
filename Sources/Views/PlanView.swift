import SwiftUI

struct PlanView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme
    @State private var section: Int = 0
    @State private var showAddSheet: Bool = false
    @State private var payingDebt: KuraDebt? = nil

    private var monthKey: String { KuraDateHelper.currentMonthKey() }

    private var unpaidBillsTotal: Double {
        store.state.bills.filter { $0.lastPaidMonth != monthKey }.reduce(0) { $0 + $1.amount }
    }

    private var shoppingPendingTotal: Double {
        store.state.shopping.filter { !$0.bought }.reduce(0) { $0 + $1.amount }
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
                        Text(store.isThai ? "ช้อปปิ้ง" : "Shopping").tag(1)
                        Text(store.isThai ? "หนี้" : "Debts").tag(2)
                    }
                    .pickerStyle(.segmented)

                    summaryCard

                    if section == 0 {
                        billsContent
                    } else if section == 1 {
                        shoppingContent
                    } else {
                        debtsContent
                    }
                }
                .padding(16)
            }
            .background(KuraPalette.canvas(for: scheme).ignoresSafeArea())
            .navigationTitle(store.isThai ? "วางแผน" : "Plan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .tint(KuraPalette.accent)
                }
            }
            .sheet(isPresented: $showAddSheet) {
                PlanAddSheet(section: section)
                    .environmentObject(store)
                    .presentationDetents([.medium])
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
            label = store.isThai ? "บิลค้างชำระเดือนนี้" : "Unpaid Bills This Month"
            value = unpaidBillsTotal
            accent = .orange
        } else if section == 1 {
            label = store.isThai ? "ยอดรายการรอซื้อ" : "Pending Shopping Total"
            value = shoppingPendingTotal
            accent = .purple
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

    @ViewBuilder
    private var billsContent: some View {
        if store.state.bills.isEmpty {
            emptyState(icon: "doc.text", text: store.isThai ? "ยังไม่มีบิลประจำเดือน กด + เพื่อเพิ่ม" : "No bills yet. Tap + to add.")
        } else {
            ForEach(store.state.bills.sorted(by: { $0.dueDay < $1.dueDay })) { bill in
                let isPaid = bill.lastPaidMonth == monthKey
                HStack(spacing: 12) {
                    VStack(spacing: 2) {
                        Text("\(bill.dueDay)")
                            .font(.headline.weight(.bold))
                            .monospacedDigit()
                        Text(store.isThai ? "วันที่" : "Day")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 44, height: 44)
                    .background(Color(hex: bill.color ?? "#F59E0B").opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(bill.name).font(.subheadline.weight(.semibold))
                        Text(store.pocketName(for: bill.pocketId))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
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
                        }
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                .contextMenu {
                    Button(role: .destructive) {
                        store.deleteBill(id: bill.id)
                    } label: {
                        Label(store.isThai ? "ลบบิล" : "Delete", systemImage: "trash")
                    }
                }
            }
        }
    }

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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.subheadline.weight(.medium))
                            .strikethrough(item.bought)
                            .foregroundStyle(item.bought ? .secondary : .primary)
                        Text(store.pocketName(for: item.pocketId))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(KuraDateHelper.formatMoney(item.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(item.bought ? .secondary : .primary)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                .contextMenu {
                    if !item.bought && item.amount > 0 {
                        Button {
                            store.toggleShoppingBought(id: item.id, recordTransaction: true)
                        } label: {
                            Label(store.isThai ? "ซื้อแล้ว + หักกระเป๋า" : "Bought & Deduct", systemImage: "creditcard")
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

    @ViewBuilder
    private var debtsContent: some View {
        if store.state.debts.isEmpty {
            emptyState(icon: "arrow.left.arrow.right.circle", text: store.isThai ? "ไม่มีรายการหนี้สิน กด + เพื่อเพิ่ม" : "No debts recorded. Tap + to add.")
        } else {
            ForEach(store.state.debts) { debt in
                let ratio = debt.amount > 0 ? min(1.0, max(0.0, debt.paid / debt.amount)) : 0
                let isOwed = debt.direction == "owed"
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(debt.name).font(.subheadline.weight(.semibold))
                            Text(isOwed ? (store.isThai ? "ลูกหนี้ (รอรับคืน)" : "Owed to you") : (store.isThai ? "เจ้าหนี้ (ต้องคืน)" : "You owe"))
                                .font(.caption2)
                                .foregroundStyle(isOwed ? .green : .orange)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            Text((store.isThai ? "จาก " : "of ") + KuraDateHelper.formatMoney(debt.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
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
                        } else {
                            Label(store.isThai ? "ปิดยอดแล้ว" : "Settled", systemImage: "checkmark.seal.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                .contextMenu {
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

private struct PlanAddSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    let section: Int

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var dueDay: Int = 1
    @State private var direction: String = "owe"
    @State private var pocketId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อรายการ" : "Name", text: $name)
                TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                if section == 0 {
                    Stepper((store.isThai ? "ครบกำหนดวันที่ " : "Due day ") + "\(dueDay)", value: $dueDay, in: 1...31)
                }
                if section == 2 {
                    Picker(store.isThai ? "ประเภท" : "Direction", selection: $direction) {
                        Text(store.isThai ? "ต้องคืนเขา" : "You owe").tag("owe")
                        Text(store.isThai ? "รอรับคืน" : "Owed to you").tag("owed")
                    }
                }
                if !store.state.pockets.isEmpty {
                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $pocketId) {
                        ForEach(store.state.pockets) { pk in
                            Text(pk.name).tag(pk.id)
                        }
                    }
                }
            }
            .navigationTitle(section == 0 ? (store.isThai ? "เพิ่มบิล" : "New Bill") : (section == 1 ? (store.isThai ? "เพิ่มของที่ต้องซื้อ" : "New Item") : (store.isThai ? "เพิ่มหนี้สิน" : "New Debt")))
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
                            store.addBill(name: name, amount: amt, dueDay: dueDay, pocketId: pid)
                        } else if section == 1 {
                            store.addShoppingItem(name: name, amount: amt, pocketId: pid)
                        } else {
                            store.addDebt(name: name, amount: amt, direction: direction, pocketId: pid)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if pocketId.isEmpty { pocketId = store.state.pockets.first?.id ?? "" }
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
