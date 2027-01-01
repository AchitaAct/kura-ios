import SwiftUI

struct PlanView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    /// Exact Kura Web v4 order: 0 = บิล, 1 = ช้อปปิ้ง, 2 = หนี้สิน, 3 = ประวัติ
    @Binding var section: Int
    var popToTopTrigger: Int = 0

    // Filters & Sorting
    @State private var billFilter: String = "all" // "all" | "monthly" | "yearly" | "other"
    @State private var billSort: String = "due"   // "due" | "amount" | "name"
    @State private var shoppingFilter: String = "all"
    @State private var debtFilter: String = "all" // "all" | "owe" | "installment" | "owed" | "settled"

    // Sheets & Alerts
    @State private var showAddBill: Bool = false
    @State private var editingBill: KuraBill? = nil
    @State private var payingBill: KuraBill? = nil
    @State private var pendingResetScope: String? = nil

    // Universal Delete Confirmation
    @State private var pendingDeleteKind: String? = nil
    @State private var pendingDeleteId: String? = nil
    @State private var pendingDeleteLabel: String = "" 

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

                ScrollViewReader { proxy in
                    List {
                        Color.clear
                            .frame(height: 0)
                            .id("planTop")
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        switch section {
                        case 0: billsSection
                        case 1: shoppingSection
                        case 2: debtsSection
                        default: historySection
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
                            proxy.scrollTo("planTop", anchor: .top)
                        }
                    }
                    .clipped()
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
        .sheet(item: $payingBill) { bill in
            PayBillConfirmSheet(bill: bill).environmentObject(store)
        }
        .alert(
            resetScopeAlertTitle(pendingResetScope ?? "monthly"),
            isPresented: Binding(get: { pendingResetScope != nil }, set: { if !$0 { pendingResetScope = nil } })
        ) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingResetScope = nil }
            Button(store.isThai ? "รีเซ็ต" : "Reset", role: .destructive) {
                if let scope = pendingResetScope {
                    store.resetBills(scope: scope)
                }
                pendingResetScope = nil
            }
        } message: {
            Text(store.isThai
                 ? "สถานะ 'จ่ายแล้ว' ของบิลในหมวดที่เลือกจะถูกรีเซ็ตกลับเป็นรอจ่าย"
                 : "Paid status for bills in the selected cycle will be reset to unpaid.")
        }
        .alert(
            store.isThai ? "ยืนยันการลบ?" : "Confirm Delete?",
            isPresented: Binding(get: { pendingDeleteKind != nil && pendingDeleteId != nil }, set: {
                if !$0 { pendingDeleteKind = nil; pendingDeleteId = nil }
            })
        ) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {
                pendingDeleteKind = nil; pendingDeleteId = nil
            }
            Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                if let kind = pendingDeleteKind, let id = pendingDeleteId {
                    switch kind {
                    case "bill": store.deleteBill(id: id)
                    case "shopping": store.deleteShoppingItem(id: id)
                    case "debt": store.deleteDebt(id: id)
                    case "purchase": store.deletePurchaseHistory(id: id)
                    default: break
                    }
                }
                pendingDeleteKind = nil; pendingDeleteId = nil
            }
        } message: {
            Text(store.isThai ? "ต้องการลบ '\(pendingDeleteLabel)' ใช่หรือไม่?" : "Delete '\(pendingDeleteLabel)'?")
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

    // MARK: - 0. Bills Section (Grouped by Cycle Before Sort + Multi-Scope Reset)

    private func resetScopeAlertTitle(_ scope: String) -> String {
        switch scope {
        case "monthly": return store.isThai ? "รีเซ็ตบิลรายเดือนทั้งหมด?" : "Reset Monthly Bills?"
        case "yearly": return store.isThai ? "รีเซ็ตบิลรายปีทั้งหมด?" : "Reset Yearly Bills?"
        case "other": return store.isThai ? "รีเซ็ตบิลรอบอื่นๆ ทั้งหมด?" : "Reset Other-Cycle Bills?"
        default: return store.isThai ? "รีเซ็ตบิลทั้งหมดทุกรอบ?" : "Reset All Bills?"
        }
    }

    private func sortBills(_ list: [KuraBill]) -> [KuraBill] {
        switch billSort {
        case "amount":
            return list.sorted { $0.amount > $1.amount }
        case "name":
            return list.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        default:
            return list.sorted { $0.dueDay < $1.dueDay }
        }
    }

    private var groupedBills: [(key: String, title: String, bills: [KuraBill])] {
        let monthly = sortBills(store.state.bills.filter { $0.cycleGroup == "monthly" })
        let yearly = sortBills(store.state.bills.filter { $0.cycleGroup == "yearly" })
        let other = sortBills(store.state.bills.filter { $0.cycleGroup == "other" })

        switch billFilter {
        case "monthly":
            return monthly.isEmpty ? [] : [("monthly", store.isThai ? "บิลรายเดือน" : "Monthly Bills", monthly)]
        case "yearly":
            return yearly.isEmpty ? [] : [("yearly", store.isThai ? "บิลรายปี" : "Yearly Bills", yearly)]
        case "other":
            return other.isEmpty ? [] : [("other", store.isThai ? "บิลรอบอื่นๆ" : "Other Cycles", other)]
        default:
            var groups: [(key: String, title: String, bills: [KuraBill])] = []
            if !monthly.isEmpty { groups.append(("monthly", store.isThai ? "บิลรายเดือน" : "Monthly Bills", monthly)) }
            if !yearly.isEmpty { groups.append(("yearly", store.isThai ? "บิลรายปี" : "Yearly Bills", yearly)) }
            if !other.isEmpty { groups.append(("other", store.isThai ? "บิลรอบอื่นๆ" : "Other Cycles", other)) }
            return groups
        }
    }

    @ViewBuilder
    private var billsSection: some View {
        let curMonth = KuraDateHelper.currentMonthKey()
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    planFilterChip(active: billFilter == "all", title: store.isThai ? "ทั้งหมด" : "All") { billFilter = "all" }
                    planFilterChip(active: billFilter == "monthly", title: store.isThai ? "รายเดือน" : "Monthly") { billFilter = "monthly" }
                    planFilterChip(active: billFilter == "yearly", title: store.isThai ? "รายปี" : "Yearly") { billFilter = "yearly" }
                    planFilterChip(active: billFilter == "other", title: store.isThai ? "รอบอื่นๆ" : "Other") { billFilter = "other" }
                }
            }

            // Sort + Multi-Scope Reset Bar
            HStack(spacing: 8) {
                Menu {
                    Button { billSort = "due" } label: {
                        Label(store.isThai ? "เรียงตามวันครบกำหนด" : "Sort by Due Day", systemImage: billSort == "due" ? "checkmark" : "calendar")
                    }
                    Button { billSort = "amount" } label: {
                        Label(store.isThai ? "เรียงตามยอดเงิน (มาก → น้อย)" : "Sort by Amount", systemImage: billSort == "amount" ? "checkmark" : "arrow.down.circle")
                    }
                    Button { billSort = "name" } label: {
                        Label(store.isThai ? "เรียงตามชื่อบิล" : "Sort by Name", systemImage: billSort == "name" ? "checkmark" : "textformat")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 11, weight: .semibold))
                        Text(billSort == "amount" ? (store.isThai ? "ยอดเงิน" : "Amount")
                             : (billSort == "name" ? (store.isThai ? "ชื่อบิล" : "Name")
                                : (store.isThai ? "วันครบกำหนด" : "Due Day")))
                            .font(store.appFont(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color.secondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(KuraPalette.card(for: scheme), in: Capsule())
                    .overlay(Capsule().strokeBorder(KuraPalette.hairline(for: scheme), lineWidth: 0.9))
                }

                Spacer()

                Menu {
                    Button(role: .destructive) { pendingResetScope = "monthly" } label: {
                        Label(store.isThai ? "รีเซ็ตบิลรายเดือน" : "Reset Monthly Bills", systemImage: "calendar")
                    }
                    Button(role: .destructive) { pendingResetScope = "yearly" } label: {
                        Label(store.isThai ? "รีเซ็ตบิลรายปี" : "Reset Yearly Bills", systemImage: "calendar.badge.clock")
                    }
                    Button(role: .destructive) { pendingResetScope = "other" } label: {
                        Label(store.isThai ? "รีเซ็ตบิลรอบอื่นๆ" : "Reset Other Cycles", systemImage: "repeat")
                    }
                    Divider()
                    Button(role: .destructive) { pendingResetScope = "all" } label: {
                        Label(store.isThai ? "รีเซ็ตบิลทั้งหมดทุกรอบ" : "Reset All Bills", systemImage: "arrow.counterclockwise")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .bold))
                        Text(store.isThai ? "รีเซ็ตบิล" : "Reset Bills")
                            .font(store.appFont(size: 12, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Color.orange)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.orange.opacity(0.14), in: Capsule())
                }
            }

        }
        .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))

        if groupedBills.isEmpty {
            emptyPlanCard(store.isThai ? "ยังไม่มีรายการบิลในหมวดนี้" : "No bills in this category")
                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
        } else {
            ForEach(groupedBills, id: \.key) { group in
                let groupTotal = group.bills.reduce(0) { $0 + $1.amount }
                HStack {
                    Text("\(group.title) (\(group.bills.count))")
                        .font(store.appFont(size: 13, weight: .bold))
                        .foregroundStyle(Color.secondary)
                    Spacer()
                    Text(KuraDateHelper.formatMoney(groupTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 12, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.secondary)
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                .kuraPlainListRow(insets: EdgeInsets(top: 4, leading: 16, bottom: 6, trailing: 16))

                ForEach(group.bills) { bill in
                    let isPaid = bill.lastPaidMonth == curMonth
                                VStack(alignment: .leading, spacing: 10) {
                                    Button {
                                        editingBill = bill
                                    } label: {
                                        HStack(alignment: .center, spacing: 10) {
                                            VStack(alignment: .leading, spacing: 4) {
                                                HStack(spacing: 6) {
                                                    Text(bill.name)
                                                        .font(store.appFont(size: 14.5, weight: .bold))
                                                        .foregroundStyle(Color.primary)
                                                        .lineLimit(2)
                                                        .multilineTextAlignment(.leading)
                                                    if isPaid {
                                                        Text(store.isThai ? "จ่ายแล้ว" : "Paid")
                                                            .font(store.appFont(size: 10, weight: .bold))
                                                            .foregroundStyle(Color.white)
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 2)
                                                            .background(Color.green, in: Capsule())
                                                    }
                                                }
                                                HStack(spacing: 5) {
                                                    if bill.cycleGroup != "monthly" {
                                                        Text(bill.cycleDisplayLabel(isThai: store.isThai))
                                                            .font(store.appFont(size: 10, weight: .semibold))
                                                            .foregroundStyle(store.accentColor)
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 1.5)
                                                            .background(store.accentColor.opacity(0.14), in: Capsule())
                                                    }
                                                    Text((bill.dueText ?? (store.isThai ? "ทุกวันที่ \(bill.dueDay)" : "Day \(bill.dueDay)")) + " · " + ((bill.pocketId?.isEmpty == false) ? store.pocketName(for: bill.pocketId) : (store.isThai ? "ไม่ตัดบัญชี" : "No pocket")))
                                                        .font(store.appFont(size: 11.5, weight: .regular))
                                                        .foregroundStyle(Color.secondary)
                                                        .lineLimit(1)
                                                }
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)

                                            HStack(spacing: 8) {
                                                Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                                    .font(store.appFont(size: 15, weight: .bold))
                                                    .monospacedDigit()
                                                    .contentTransition(.numericText())
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                KuraChevron()
                                            }
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if !isPaid || (bill.note?.isEmpty == false) {
                                        HStack(spacing: 8) {
                                            if let note = bill.note, !note.isEmpty {
                                                Text(note)
                                                    .font(store.appFont(size: 11.5, weight: .regular))
                                                    .foregroundStyle(Color.secondary)
                                                    .lineLimit(2)
                                            }
                                            Spacer()
                                            if !isPaid {
                                                Button {
                                                    payingBill = bill
                                                } label: {
                                                    Text(store.isThai ? "จ่ายแล้ว" : "Pay")
                                                        .font(store.appFont(size: 11.5, weight: .bold))
                                                        .foregroundStyle(Color.white)
                                                        .padding(.horizontal, 14)
                                                        .padding(.vertical, 7)
                                                        .background(Color.green, in: Capsule())
                                                        .contentShape(Capsule())
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }
                                .padding(15)
                                .kuraCardGlass(cornerRadius: 18, tint: isPaid ? Color.green.opacity(0.05) : nil)
                                .contextMenu {
                                    Button { editingBill = bill } label: {
                                        Label(store.isThai ? "แก้ไขบิล" : "Edit Bill", systemImage: "pencil")
                                    }
                                    if !isPaid {
                                        Button { payingBill = bill } label: {
                                            Label(store.isThai ? "บันทึกว่าจ่ายแล้ว" : "Mark Paid", systemImage: "checkmark.circle")
                                        }
                                    }
                                    Divider()
                                    Button(role: .destructive) {
                                        pendingDeleteKind = "bill"; pendingDeleteId = bill.id; pendingDeleteLabel = bill.name
                                    } label: {
                                        Label(store.isThai ? "ลบบิล" : "Delete", systemImage: "trash")
                                    }
                                                .tint(.red)
                                }
                                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 10, trailing: 16))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        pendingDeleteKind = "bill"; pendingDeleteId = bill.id; pendingDeleteLabel = bill.name
                                    } label: {
                                        Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                                    }
                                                .tint(.red)
                                }
                }
            }
        }
    }

    // MARK: - 1. Shopping Section (2-Row Non-Wrapping Card Layout)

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

    @ViewBuilder
    private var shoppingSection: some View {
        if !shoppingCategories.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    planFilterChip(active: shoppingFilter == "all", title: store.isThai ? "ทั้งหมด" : "All") { shoppingFilter = "all" }
                    ForEach(shoppingCategories, id: \.self) { cat in
                        planFilterChip(active: shoppingFilter == cat, title: cat) { shoppingFilter = cat }
                    }
                }
            }
            .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
        }

        if filteredShopping.isEmpty {
            emptyPlanCard(store.isThai ? "ยังไม่มีรายการของอยากได้" : "No shopping items yet")
                .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16))
        } else {
            ForEach(filteredShopping) { item in
                    VStack(alignment: .leading, spacing: 10) {
                        // Row 1: Checkmark + Full-Width Title + Fixed Price
                        HStack(alignment: .top, spacing: 10) {
                            Button {
                                if item.bought {
                                    store.toggleShoppingBought(id: item.id, recordTransaction: false)
                                } else {
                                    buyingShoppingItem = item
                                }
                            } label: {
                                Image(systemName: item.bought ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 22))
                                    .foregroundStyle(item.bought ? Color.green : Color.secondary)
                                    .frame(width: 28, height: 28)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                editingShopping = item
                            } label: {
                                Text(item.name)
                                    .font(store.appFont(size: 15, weight: .semibold))
                                    .strikethrough(item.bought)
                                    .foregroundStyle(item.bought ? Color.secondary : Color.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Text(KuraDateHelper.formatMoney(item.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(store.appFont(size: 15, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(item.bought ? Color.secondary : Color.primary)
                                .fixedSize()
                        }

                        // Row 2: Compact Badge Only (tap badge area or chevron to edit)
                        HStack(spacing: 8) {
                            Button {
                                editingShopping = item
                            } label: {
                            HStack(spacing: 6) {
                                if let prio = item.priority, !prio.isEmpty {
                                    Text(prio)
                                        .font(store.appFont(size: 10.5, weight: .bold))
                                        .foregroundStyle(store.accentColor)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(store.accentColor.opacity(0.14), in: Capsule())
                                        .lineLimit(1)
                                } else if let cat = item.category?.trimmingCharacters(in: .whitespacesAndNewlines), !cat.isEmpty {
                                    Text(cat)
                                        .font(store.appFont(size: 10.5, weight: .medium))
                                        .foregroundStyle(Color.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.secondary.opacity(0.12), in: Capsule())
                                        .lineLimit(1)
                                }
                                if let note = item.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                                    Image(systemName: "doc.text")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color.secondary.opacity(0.75))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .clipped()
                            .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if !item.bought {
                                Button {
                                    buyingShoppingItem = item
                                } label: {
                                    Text(store.isThai ? "ซื้อแล้ว" : "Bought")
                                        .font(store.appFont(size: 11, weight: .bold))
                                        .foregroundStyle(Color.white)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 7)
                                        .background(store.accentColor, in: Capsule())
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .fixedSize()
                            }

                            KuraChevron()
                        }
                    }
                    .padding(15)
                    .kuraCardGlass(cornerRadius: 18)
                    .contextMenu {
                        Button { editingShopping = item } label: {
                            Label(store.isThai ? "แก้ไขรายการ" : "Edit", systemImage: "pencil")
                        }
                        if !item.bought {
                            Button { buyingShoppingItem = item } label: {
                                Label(store.isThai ? "บันทึกว่าซื้อแล้ว" : "Mark Bought", systemImage: "checkmark.circle")
                            }
                        }
                        Divider()
                        Button(role: .destructive) {
                            pendingDeleteKind = "shopping"; pendingDeleteId = item.id; pendingDeleteLabel = item.name
                        } label: {
                            Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                        }
                                                .tint(.red)
                    }
                    .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 10, trailing: 16))
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDeleteKind = "shopping"; pendingDeleteId = item.id; pendingDeleteLabel = item.name
                        } label: {
                            Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                        }
                                                .tint(.red)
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

    @ViewBuilder
    private var debtsSection: some View {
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
        .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))

        if filteredDebts.isEmpty {
            emptyPlanCard(store.isThai ? "ไม่มีรายการหนี้สินในหมวดนี้" : "No debts in this filter")
                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
        } else {
            ForEach(filteredDebts) { debt in
                let isOwed = debt.direction == "receivable"
                let accent: Color = debt.isSettled
                    ? Color.secondary
                    : (isOwed ? Color(hex: "#10B981") : (debt.isInstallment ? Color(hex: "#F59E0B") : Color.red))
                let progress = debt.amount > 0 ? min(1.0, max(0.0, debt.paid / debt.amount)) : 1.0
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                quickActionDebt = debt
                            } label: {
                                HStack(spacing: 12) {
                                    Circle()
                                        .fill(accent.opacity(0.18))
                                        .frame(width: 36, height: 36)
                                        .overlay(
                                            Image(systemName: debt.isSettled ? "checkmark" : (isOwed ? "arrow.down.left" : (debt.isInstallment ? "creditcard.fill" : "arrow.up.right")))
                                                .font(store.appFont(size: 12, weight: .bold))
                                                .foregroundStyle(accent)
                                        )
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(debt.name)
                                                .font(store.appFont(size: 14.5, weight: .bold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                            if debt.isInstallment {
                                                Text(store.isThai ? "ผ่อนชำระ" : "Installment")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(.orange)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.orange.opacity(0.16), in: Capsule())
                                                    .fixedSize()
                                            }
                                        }
                                        Text(debt.isSettled
                                             ? (store.isThai ? "ปิดยอดเรียบร้อย" : "Settled")
                                             : (isOwed ? (store.isThai ? "รอรับคืน" : "Receivable") : (debt.isInstallment ? (store.isThai ? "ผ่อนชำระรายงวด" : "Installment") : (store.isThai ? "หนี้ค้างจ่าย" : "Payable"))))
                                            .font(store.appFont(size: 11.5, weight: .regular))
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    HStack(spacing: 8) {
                                        VStack(alignment: .trailing, spacing: 1) {
                                            Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                                .font(store.appFont(size: 14.5, weight: .bold))
                                                .monospacedDigit()
                                                .contentTransition(.numericText())
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                                .foregroundStyle(accent)
                                            Text("/ " + KuraDateHelper.formatMoney(debt.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                                .font(store.appFont(size: 11, weight: .regular))
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                                .foregroundStyle(.secondary)
                                        }
                                        KuraChevron()
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            ProgressView(value: progress)
                                .tint(accent)
                        }
                        .padding(15)
                        .kuraCardGlass(cornerRadius: 18, tint: accent.opacity(0.05))
                        .contextMenu {
                            Button { quickActionDebt = debt } label: {
                                Label(store.isThai ? "บันทึกชำระ / ดูรายละเอียด" : "Record Payment", systemImage: "banknote")
                            }
                            Button { editingDebt = debt } label: {
                                Label(store.isThai ? "แก้ไขรายการหนี้" : "Edit Debt", systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                pendingDeleteKind = "debt"; pendingDeleteId = debt.id; pendingDeleteLabel = debt.name
                            } label: {
                                Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                            }
                                                .tint(.red)
                        }
                        .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 10, trailing: 16))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingDeleteKind = "debt"; pendingDeleteId = debt.id; pendingDeleteLabel = debt.name
                            } label: {
                                Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                            }
                                                .tint(.red)
                        }
            }
        }
    }

    // MARK: - 3. Purchase History Section

    @ViewBuilder
    private var historySection: some View {
        let validHistory = store.state.purchaseHistory.filter { item in
            let nm = item.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !nm.isEmpty && !nm.contains("รวมทั้งหมด") && !nm.contains("grand total")
        }
        let totalBuy = validHistory.reduce(0) { $0 + $1.price }
        let totalSell = validHistory.reduce(0) { $0 + ($1.sellPrice ?? 0) }
        let netCost = totalBuy - totalSell
        let sortedHistory = validHistory.enumerated().sorted { a, b in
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

        HStack(spacing: 8) {
            historyKPI(title: store.isThai ? "ยอดซื้อรวม" : "Bought", val: totalBuy, color: .primary)
            historyKPI(title: store.isThai ? "ขายต่อได้" : "Sold", val: totalSell, color: .green)
            historyKPI(title: store.isThai ? "ต้นทุนสุทธิ" : "Net", val: netCost, color: store.accentColor)
        }
        .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16))

        if sortedHistory.isEmpty {
            emptyPlanCard(store.isThai ? "ยังไม่มีประวัติการซื้อ-ขาย" : "No purchase history yet")
                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))
        } else {
            ForEach(sortedHistory) { item in
                            Button {
                                editingHistory = item
                            } label: {
                                HStack(alignment: .center, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(alignment: .top, spacing: 10) {
                                            Text(item.name)
                                                .font(store.appFont(size: 14.5, weight: .bold))
                                                .foregroundStyle(Color.primary)
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                                .frame(maxWidth: .infinity, alignment: .leading)

                                            VStack(alignment: .trailing, spacing: 1) {
                                                Text(KuraDateHelper.formatMoney(item.price, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                                    .font(store.appFont(size: 14.5, weight: .bold))
                                                    .monospacedDigit()
                                                    .contentTransition(.numericText())
                                                    .foregroundStyle(Color.primary)
                                                if let sell = item.sellPrice, sell > 0 {
                                                    Text("+" + KuraDateHelper.formatMoney(sell, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                                        .font(store.appFont(size: 11, weight: .semibold))
                                                        .foregroundStyle(Color.green)
                                                }
                                            }
                                            .fixedSize()
                                        }

                                        HStack(spacing: 6) {
                                            Text(KuraDateHelper.displayDateHeader(item.date, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                                                .font(store.appFont(size: 11.5, weight: .regular))
                                                .foregroundStyle(Color.secondary)
                                                .lineLimit(1)
                                            if let pay = item.paymentStatus, !pay.isEmpty {
                                                Text(pay)
                                                    .font(store.appFont(size: 10, weight: .semibold))
                                                    .foregroundStyle(Color.green)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.green.opacity(0.14), in: Capsule())
                                                    .lineLimit(1)
                                            }
                                            if let del = item.deliveryStatus, !del.isEmpty {
                                                Text(del)
                                                    .font(store.appFont(size: 10, weight: .semibold))
                                                    .foregroundStyle(Color.blue)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.blue.opacity(0.14), in: Capsule())
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    KuraChevron()
                                }
                                .padding(15)
                                .kuraCardGlass(cornerRadius: 18)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { editingHistory = item } label: {
                                    Label(store.isThai ? "แก้ไขรายการ" : "Edit", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    pendingDeleteKind = "purchase"; pendingDeleteId = item.id; pendingDeleteLabel = item.name
                                } label: {
                                    Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                                }
                                                .tint(.red)
                            }
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 10, trailing: 16))
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    pendingDeleteKind = "purchase"; pendingDeleteId = item.id; pendingDeleteLabel = item.name
                                } label: {
                                    Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                                }
                                                .tint(.red)
                            }
            }
        }
    }

    private func historyKPI(title: String, val: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(store.appFont(size: 11, weight: .regular))
                .foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(val, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(store.appFont(size: 14, weight: .bold))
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
                .font(store.appFont(size: 12, weight: .semibold))
                .foregroundStyle(active ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .kuraLiquidCapsule(tint: active ? store.accentColor : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func planIconButton(systemName: String, tint: Color, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(bg, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func emptyPlanCard(_ msg: String) -> some View {
        Text(msg)
            .font(store.appFont(size: 14, weight: .regular))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(28)
            .kuraCardGlass(cornerRadius: 20)
    }
}

// MARK: - Shared Pre-Pay Pocket Check Preview Row

struct KuraPrePayPocketPreview: View {
    @EnvironmentObject private var store: KuraStore
    let pocketId: String
    let delta: Double // negative = deduct, positive = add

    var body: some View {
        if pocketId.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "shield.checkmark.fill")
                    .foregroundStyle(.secondary)
                Text(store.isThai
                     ? "ยังไม่เลือกกระเป๋า — จะบันทึกสถานะอย่างเดียวโดยไม่ตัดเงินจากบัญชีใด"
                     : "No pocket selected — will record status only without touching any pocket balance.")
                    .font(store.appFont(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)
            }
        } else if let pocket = store.state.pockets.first(where: { $0.id == pocketId }) {
            let after = pocket.balance + delta
            let isGoal = (pocket.role ?? "").lowercased() == "goal"
            let willBeNegative = delta < 0 && after < 0
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(store.isThai ? "ยอดคงเหลือหลังทำรายการ" : "Balance after action")
                        .font(store.appFont(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: false)) → \(KuraDateHelper.formatMoney(after, hideDecimals: store.state.hideDecimals, masked: false))")
                        .font(store.appFont(size: 12.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(willBeNegative ? Color.red : (delta >= 0 ? Color.green : Color.primary))
                }
                if isGoal {
                    Label(
                        store.isThai ? "กระเป๋านี้เป็นเป้าหมายออมเงิน กรุณาเช็คก่อนยืนยัน" : "This is a savings goal pocket — double-check before confirming.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(store.appFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(.orange)
                }
                if willBeNegative {
                    Label(
                        store.isThai ? "ยอดเงินในกระเป๋าจะติดลบหลังตัดรายการนี้" : "This pocket balance will go negative.",
                        systemImage: "exclamationmark.octagon.fill"
                    )
                    .font(store.appFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(.red)
                }
            }
        }
    }
}

// MARK: - Bill Pre-Pay Confirmation Sheet

struct PayBillConfirmSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    let bill: KuraBill
    @State private var pocketId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(bill.name).font(store.appFont(size: 17, weight: .bold))
                            Text(store.isThai ? "ตรวจสอบกระเป๋าก่อนกดยืนยันจ่ายบิล" : "Verify pocket before paying bill")
                                .font(store.appFont(size: 12, weight: .regular))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: false))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.red)
                    }
                }

                Section(store.isThai ? "เลือกกระเป๋าที่จะตัดเงิน" : "Pocket to Deduct") {
                    Picker(store.isThai ? "กระเป๋าเงิน" : "Pocket", selection: $pocketId) {
                        Text(store.isThai ? "ไม่เลือก (ไม่ตัดบัญชี)" : "None (Do not deduct)").tag("")
                        ForEach(store.selectablePockets(including: pocketId)) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    KuraPrePayPocketPreview(pocketId: pocketId, delta: -bill.amount)
                }
            }
            .navigationTitle(store.isThai ? "ยืนยันการจ่ายบิล" : "Confirm Bill Payment")
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(pocketId.isEmpty
                           ? (store.isThai ? "จ่าย (ไม่ตัดบัญชี)" : "Mark Paid")
                           : (store.isThai ? "ยืนยันตัดเงิน" : "Confirm & Pay")) {
                        store.markBillPaid(
                            id: bill.id,
                            pocketId: pocketId.isEmpty ? nil : pocketId,
                            deductFromPocket: !pocketId.isEmpty
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                pocketId = bill.pocketId ?? ""
            }
        }
    }
}

// MARK: - Kura v4 Shopping "Bought" Confirmation Sheet

struct ShoppingBoughtConfirmSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    let item: KuraShoppingItem
    @State private var addToHistory: Bool = true
    @State private var pocketId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(item.name).font(store.appFont(size: 17, weight: .bold))
                        Spacer()
                        Text(KuraDateHelper.formatMoney(item.amount, hideDecimals: store.state.hideDecimals, masked: false))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(store.accentColor)
                    }
                }

                Section(store.isThai ? "ตัวเลือกเมื่อซื้อแล้ว" : "Purchase Options") {
                    Toggle(store.isThai ? "บันทึกลงประวัติการซื้อ" : "Add to Purchase History", isOn: $addToHistory)
                    Picker(store.isThai ? "หักจากกระเป๋าเงิน" : "Deduct from Pocket", selection: $pocketId) {
                        Text(store.isThai ? "ไม่เลือก (ไม่ตัดบัญชี)" : "None (Do not deduct)").tag("")
                        ForEach(store.selectablePockets(including: pocketId)) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    KuraPrePayPocketPreview(pocketId: pocketId, delta: -item.amount)
                }
            }
            .navigationTitle(store.isThai ? "ยืนยันว่าซื้อแล้ว" : "Mark as Bought")
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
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
                            deductFromPocket: !pocketId.isEmpty,
                            pocketId: pocketId.isEmpty ? nil : pocketId
                        )
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                pocketId = item.pocketId ?? ""
            }
        }
    }
}

// MARK: - Kura v4 Debt Quick Action Sheet (Pre-Pay Check / Reopen / 3-Source History + Undo / Delete)

struct DebtQuickActionSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    let debtId: String
    var onOpenEdit: () -> Void

    @State private var amountText: String = ""
    @State private var reopenAmountText: String = ""
    @State private var pocketId: String = ""
    @State private var pendingAction: String? = nil // "pay" | "add"
    @State private var pendingDeleteHistory: KuraDebtPayment? = nil
    @State private var showDeleteDebtConfirm: Bool = false

    private var debt: KuraDebt? {
        store.state.debts.first(where: { $0.id == debtId })
    }

    private func matchedLegacyTransactions(for debt: KuraDebt) -> [KuraDebtPayment] {
        let nameLow = debt.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !nameLow.isEmpty else { return [] }
        let debtKeywords = ["คืนหนี้", "จ่ายหนี้", "รับคืน", "ให้ยืม", "กู้เพิ่ม", "ผ่อน", "หนี้", "debt", "repay", "received", "lent", "borrow"]
        let existingKeys = Set((debt.history ?? []).map { "\($0.date)|\(Int($0.amount.rounded()))|\($0.pocketId ?? "")" })
        return store.sortedTxs.compactMap { tx -> KuraDebtPayment? in
            let titleLow = tx.title.lowercased()
            let noteLow = (tx.note ?? "").lowercased()
            guard titleLow.contains(nameLow) || noteLow.contains(nameLow) else { return nil }
            let looksLikeDebt = debtKeywords.contains { titleLow.contains($0) || noteLow.contains($0) }
            guard looksLikeDebt else { return nil }
            let key = "\(tx.date)|\(Int(tx.amount.rounded()))|\(tx.pocketId)"
            if existingKeys.contains(key) { return nil }
            let isAdd = titleLow.contains("+") || titleLow.contains("เพิ่ม") || titleLow.contains("ยืมเพิ่ม") || titleLow.contains("กู้")
            return KuraDebtPayment(
                id: tx.id,
                date: tx.date,
                amount: tx.amount,
                kind: isAdd ? "add" : "pay",
                pocketId: tx.pocketId,
                note: tx.title
            )
        }
    }

    var body: some View {
        NavigationStack {
            if let debt {
                let isOwed = debt.direction == "receivable"
                let enteredAmt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                let effectivePayAmt = enteredAmt > 0 ? min(debt.remaining, enteredAmt) : debt.remaining
                let payDelta: Double = isOwed ? effectivePayAmt : -effectivePayAmt

                Form {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(debt.name).font(store.appFont(size: 17, weight: .bold))
                                Text(isOwed
                                     ? (store.isThai ? "ยอดรอรับคืนคงเหลือ" : "Remaining receivable")
                                     : (store.isThai ? "ยอดหนี้คงเหลือ" : "Remaining balance"))
                                    .font(store.appFont(size: 12, weight: .regular))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: false))
                                .font(store.appFont(size: 19, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(isOwed ? Color(hex: "#10B981") : (debt.isInstallment ? Color(hex: "#F59E0B") : Color.red))
                        }
                    }

                    if debt.isSettled {
                        Section(store.isThai ? "ปิดยอดแล้ว — ต้องการเปิดใหม่ไหม?" : "Settled — Reopen Debt?") {
                            if debt.amount <= 0 {
                                TextField(store.isThai ? "ระบุยอดที่ต้องการเปิดใหม่ (บาท)" : "Enter amount to reopen", text: $reopenAmountText)
                                    .keyboardType(.decimalPad)
                                    .font(store.appFont(size: 16, weight: .semibold))
                            }
                            Button {
                                let reopenVal = Double(reopenAmountText.replacingOccurrences(of: ",", with: ""))
                                store.reopenDebt(id: debt.id, reopenAmount: (debt.amount <= 0) ? reopenVal : nil)
                                dismiss()
                            } label: {
                                Label(store.isThai ? "เปิดยอดหนี้นี้อีกครั้ง" : "Reopen Debt", systemImage: "arrow.uturn.backward.circle.fill")
                                    .font(store.appFont(size: 14, weight: .bold))
                                    .foregroundStyle(.orange)
                            }
                            .disabled(debt.amount <= 0 && (Double(reopenAmountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                        }
                    } else {
                        Section(store.isThai ? "ทำรายการด่วน" : "Quick Action") {
                            TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(store.appFont(size: 19, weight: .bold))

                            Picker(store.isThai ? "กระเป๋าเงินที่จะตัด / รับ" : "Pocket", selection: $pocketId) {
                                Text(store.isThai ? "ไม่เลือก (ไม่ตัดบัญชี)" : "None (Do not affect pocket)").tag("")
                                ForEach(store.selectablePockets(including: pocketId)) { p in
                                    Text(p.name).tag(p.id)
                                }
                            }

                            KuraPrePayPocketPreview(pocketId: pocketId, delta: payDelta)

                            let pocketSuffix = pocketId.isEmpty
                                ? (store.isThai ? " (ไม่ตัดบัญชี)" : " (No pocket)")
                                : " • \(store.pocketName(for: pocketId))"

                            Button {
                                pendingAction = "pay"
                            } label: {
                                Label(
                                    (isOwed ? (store.isThai ? "รับเงินคืน" : "Receive") : (store.isThai ? "จ่ายคืนหนี้" : "Pay Debt")) + pocketSuffix,
                                    systemImage: "checkmark.circle.fill"
                                )
                                .font(store.appFont(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.green, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(effectivePayAmt <= 0)

                            Button {
                                pendingAction = "add"
                            } label: {
                                Label(
                                    (isOwed ? (store.isThai ? "+ ให้ยืมเพิ่ม" : "+ Lend More") : (store.isThai ? "+ เพิ่มยอดหนี้" : "+ Add Debt")) + pocketSuffix,
                                    systemImage: "plus.circle.fill"
                                )
                                .font(store.appFont(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.red, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(enteredAmt <= 0)
                        }
                    }

                    // Debt Payment History Section (3 sources: debt.history + matched legacy txs + legacy Sheet note)
                    let recordedHistory: [KuraDebtPayment] = (debt.history ?? []) + matchedLegacyTransactions(for: debt)
                    let legacyNote = (debt.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

                    Section(store.isThai ? "ประวัติการจ่าย / รับคืน (\(recordedHistory.count))" : "Payment History (\(recordedHistory.count))") {
                        if recordedHistory.isEmpty && legacyNote.isEmpty {
                            Text(store.isThai ? "ยังไม่มีประวัติการทำรายการของยอดนี้" : "No payment history recorded yet")
                                .font(store.appFont(size: 13, weight: .regular))
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(recordedHistory) { entry in
                                let isAdd = entry.kind == "add"
                                HStack(spacing: 10) {
                                    Image(systemName: isAdd ? "plus.circle.fill" : "checkmark.circle.fill")
                                        .foregroundStyle(isAdd ? Color.red : Color.green)
                                        .font(.system(size: 16))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.note?.isEmpty == false
                                             ? (entry.note ?? "")
                                             : (isAdd
                                                ? (isOwed ? (store.isThai ? "ให้ยืมเพิ่ม" : "Lent more") : (store.isThai ? "เพิ่มยอดหนี้" : "Added debt"))
                                                : (isOwed ? (store.isThai ? "รับเงินคืน" : "Received payment") : (store.isThai ? "จ่ายคืนหนี้" : "Paid debt"))))
                                            .font(store.appFont(size: 13.5, weight: .semibold))
                                        HStack(spacing: 6) {
                                            Text(KuraDateHelper.displayDateHeader(entry.date, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                                            if let pid = entry.pocketId, !pid.isEmpty {
                                                Text("• " + store.pocketName(for: pid))
                                            } else {
                                                Text(store.isThai ? "• ไม่ตัดบัญชี" : "• No pocket")
                                            }
                                        }
                                        .font(store.appFont(size: 11, weight: .regular))
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text((isAdd ? "+" : "-") + KuraDateHelper.formatMoney(entry.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(store.appFont(size: 13.5, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(isAdd ? Color.red : Color.green)
                                    Button {
                                        pendingDeleteHistory = entry
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.red.opacity(0.8))
                                            .padding(6)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 2)
                            }
                            if !legacyNote.isEmpty {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(store.isThai ? "บันทึกเดิม / หมายเหตุ" : "Legacy Note / Log")
                                        .font(store.appFont(size: 11, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(legacyNote)
                                        .font(store.appFont(size: 13, weight: .regular))
                                        .foregroundStyle(.primary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    Section {
                        Button {
                            onOpenEdit()
                        } label: {
                            Label(store.isThai ? "แก้ไขรายละเอียดหนี้สิน" : "Edit Debt Details", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            showDeleteDebtConfirm = true
                        } label: {
                            Label(store.isThai ? "ลบรายการหนี้นี้" : "Delete This Debt", systemImage: "trash")
                        }
                                                .tint(.red)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .kuraKeyboardDoneToolbar(isThai: store.isThai)
                .navigationTitle(store.isThai ? "จัดการหนี้สินด่วน" : "Debt Quick Action")
                .scrollContentBackground(.hidden)
                .background(KuraAmbientBackdrop())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(store.isThai ? "ปิด" : "Close") { dismiss() }
                    }
                }
                .alert(
                    store.isThai ? "ยืนยันก่อนบันทึก?" : "Confirm Action?",
                    isPresented: Binding(get: { pendingAction != nil }, set: { if !$0 { pendingAction = nil } })
                ) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingAction = nil }
                    Button(store.isThai ? "ยืนยัน" : "Confirm") {
                        if pendingAction == "pay" {
                            if effectivePayAmt > 0 {
                                store.recordDebtPayment(
                                    id: debt.id,
                                    paymentAmount: effectivePayAmt,
                                    pocketId: pocketId.isEmpty ? nil : pocketId,
                                    affectPocket: !pocketId.isEmpty
                                )
                                dismiss()
                            }
                        } else if pendingAction == "add" {
                            if enteredAmt > 0 {
                                store.addDebtAmount(
                                    id: debt.id,
                                    addedAmount: enteredAmt,
                                    affectPocket: !pocketId.isEmpty,
                                    pocketId: pocketId.isEmpty ? nil : pocketId
                                )
                                dismiss()
                            }
                        }
                        pendingAction = nil
                    }
                } message: {
                    let actLabel = pendingAction == "add"
                        ? (isOwed ? (store.isThai ? "ให้ยืมเพิ่ม" : "Lend more") : (store.isThai ? "เพิ่มยอดหนี้" : "Add debt"))
                        : (isOwed ? (store.isThai ? "รับเงินคืน" : "Receive payment") : (store.isThai ? "จ่ายคืนหนี้" : "Pay debt"))
                    let amtShow = pendingAction == "add" ? enteredAmt : effectivePayAmt
                    let pocketDesc = pocketId.isEmpty
                        ? (store.isThai ? "ไม่ตัดกระเป๋าเงินใดๆ" : "No pocket will be affected")
                        : (store.isThai ? "กระเป๋า: \(store.pocketName(for: pocketId))" : "Pocket: \(store.pocketName(for: pocketId))")
                    Text("\(actLabel) \(debt.name) จำนวน \(KuraDateHelper.formatMoney(amtShow, hideDecimals: store.state.hideDecimals, masked: false)) • \(pocketDesc)")
                }
                .alert(
                    store.isThai ? "ลบและย้อนรายการนี้?" : "Undo & Delete Entry?",
                    isPresented: Binding(get: { pendingDeleteHistory != nil }, set: { if !$0 { pendingDeleteHistory = nil } })
                ) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeleteHistory = nil }
                    Button(store.isThai ? "ลบและคืนยอด" : "Delete & Revert", role: .destructive) {
                        if let entry = pendingDeleteHistory {
                            store.deleteDebtPaymentEntry(debtId: debt.id, entry: entry, revertPocket: true)
                        }
                        pendingDeleteHistory = nil
                    }
                } message: {
                    Text(store.isThai
                         ? "ระบบจะลบรายการประวัตินี้ คืนยอดหนี้ และคืนยอดกระเป๋าเงินให้ (หากรายการนี้เคยตัดบัญชี)"
                         : "This will remove the history entry, revert the debt balance, and restore the pocket balance if affected.")
                }
                .alert(
                    store.isThai ? "ลบรายการหนี้นี้?" : "Delete Debt?",
                    isPresented: $showDeleteDebtConfirm
                ) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                    Button(store.isThai ? "ลบเลย" : "Delete", role: .destructive) {
                        store.deleteDebt(id: debt.id)
                        dismiss()
                    }
                } message: {
                    Text(debt.name)
                }
                .onAppear {
                    pocketId = debt.pocketId ?? ""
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
    @State private var cyclePreset: String = "monthly" // monthly | yearly | weekly | biweekly | quarterly | semiannual | custom
    @State private var customCycleText: String = ""
    @State private var pocketId: String = ""
    @State private var note: String = ""

    private var resolvedCycle: String {
        if cyclePreset == "custom" {
            let trimmed = customCycleText.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "other" : trimmed
        }
        return cyclePreset
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(store.isThai ? "ข้อมูลบิล" : "Bill Details") {
                    TextField(store.isThai ? "ชื่อบิล (เช่น ค่าเน็ต, Netflix, ประกัน)" : "Bill name", text: $name)
                    TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                }

                Section(store.isThai ? "รอบการชำระ" : "Billing Cycle") {
                    Picker(store.isThai ? "รูปแบบรอบบิล" : "Cycle", selection: $cyclePreset) {
                        Text(store.isThai ? "รายเดือน" : "Monthly").tag("monthly")
                        Text(store.isThai ? "รายปี" : "Yearly").tag("yearly")
                        Text(store.isThai ? "รายสัปดาห์" : "Weekly").tag("weekly")
                        Text(store.isThai ? "ทุก 2 สัปดาห์" : "Every 2 Weeks").tag("biweekly")
                        Text(store.isThai ? "รายไตรมาส (3 เดือน)" : "Quarterly (3 Mo)").tag("quarterly")
                        Text(store.isThai ? "ราย 6 เดือน" : "Semi-Annual (6 Mo)").tag("semiannual")
                        Text(store.isThai ? "กำหนดเอง..." : "Custom...").tag("custom")
                    }

                    if cyclePreset == "custom" {
                        TextField(store.isThai ? "ระบุรอบเอง (เช่น ทุก 45 วัน, ทุกเทอม)" : "Custom cycle (e.g. Every 45 days)", text: $customCycleText)
                    }

                    Stepper(store.isThai ? "วันครบกำหนด: วันที่ \(dueDay)" : "Due Day: \(dueDay)", value: $dueDay, in: 1...31)
                    TextField(store.isThai ? "ข้อความรอบกำหนด (เช่น 15 ต.ค., ทุกวันศุกร์)" : "Due label (optional)", text: $dueText)
                }

                Section(store.isThai ? "กระเป๋าเงิน & หมายเหตุ" : "Pocket & Note") {
                    Picker(store.isThai ? "หักจากกระเป๋า (ค่าเริ่มต้น)" : "Default Pocket", selection: $pocketId) {
                        Text(store.isThai ? "ไม่เลือก (ถามทุกครั้ง / ไม่ตัดบัญชี)" : "None (Do not deduct)").tag("")
                        ForEach(store.selectablePockets(including: pocketId)) { p in Text(p.name).tag(p.id) }
                    }
                    TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note, axis: .vertical)
                        .lineLimit(2...)
                }
                if let editing {
                    Section {
                        if editing.lastPaidMonth == KuraDateHelper.currentMonthKey() {
                            Button {
                                store.unmarkBillPaid(id: editing.id, revertPocket: true)
                                dismiss()
                            } label: {
                                Label(store.isThai ? "ยกเลิกสถานะจ่ายแล้ว (คืนยอดกระเป๋า)" : "Unmark Paid (Revert Pocket)", systemImage: "arrow.uturn.backward")
                                    .foregroundStyle(.orange)
                            }
                        }
                        Button(role: .destructive) {
                            store.deleteBill(id: editing.id)
                            dismiss()
                        } label: {
                            Label(store.isThai ? "ลบบิลนี้" : "Delete Bill", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มบิลใหม่" : "New Bill") : (store.isThai ? "แก้ไขบิล" : "Edit Bill"))
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        if let editing {
                            store.updateBill(id: editing.id, name: name, amount: amt, dueDay: dueDay, dueText: dueText, cycle: resolvedCycle, pocketId: pocketId, note: note)
                        } else {
                            store.addBill(name: name, amount: amt, dueDay: dueDay, dueText: dueText, cycle: resolvedCycle, pocketId: pocketId, note: note)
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
                    let rawCycle = (editing.cycle ?? "monthly").trimmingCharacters(in: .whitespacesAndNewlines)
                    let presets = ["monthly", "yearly", "weekly", "biweekly", "quarterly", "semiannual"]
                    if presets.contains(rawCycle.lowercased()) {
                        cyclePreset = rawCycle.lowercased()
                    } else if editing.isYearly {
                        cyclePreset = "yearly"
                    } else if !editing.isOtherCycle {
                        cyclePreset = "monthly"
                    } else {
                        cyclePreset = "custom"
                        customCycleText = rawCycle == "other" ? "" : rawCycle
                    }
                    pocketId = editing.pocketId ?? ""
                    note = editing.note ?? ""
                } else {
                    pocketId = ""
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
                    Text(store.isThai ? "ไม่เลือก (ไม่ตัดบัญชี)" : "None (Do not deduct)").tag("")
                    ForEach(store.selectablePockets(including: pocketId)) { p in Text(p.name).tag(p.id) }
                }
                TextField(store.isThai ? "รายละเอียด / สเปก" : "Spec / Note", text: $note, axis: .vertical)
                    .lineLimit(2...)
                if let editing {
                    Section {
                        Button(role: .destructive) {
                            store.deleteShoppingItem(id: editing.id)
                            dismiss()
                        } label: {
                            Label(store.isThai ? "ลบรายการนี้" : "Delete Item", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มของอยากได้" : "New Shopping Item") : (store.isThai ? "แก้ไขรายการช้อปปิ้ง" : "Edit Item"))
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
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
                    pocketId = editing.pocketId ?? ""
                    note = editing.note ?? ""
                } else {
                    pocketId = ""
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
                    Text(store.isThai ? "ไม่เลือก (ไม่ตัดบัญชี)" : "None (Do not deduct)").tag("")
                    ForEach(store.selectablePockets(including: pocketId)) { p in Text(p.name).tag(p.id) }
                }
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note, axis: .vertical)
                    .lineLimit(2...)
                if let editing {
                    Section {
                        Button(role: .destructive) {
                            store.deleteDebt(id: editing.id)
                            dismiss()
                        } label: {
                            Label(store.isThai ? "ลบรายการหนี้นี้" : "Delete Debt", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มหนี้สิน" : "New Debt") : (store.isThai ? "แก้ไขหนี้สิน" : "Edit Debt"))
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let dir = (kind == "owed") ? "receivable" : "owe"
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
                    pocketId = editing.pocketId ?? ""
                    note = editing.note ?? ""
                } else {
                    pocketId = ""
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
    @State private var hasDate: Bool = true
    @State private var date: Date = Date()
    @State private var category: String = ""
    @State private var paymentStatus: String = ""
    @State private var deliveryStatus: String = ""
    @State private var note: String = ""

    private func normalizedPaymentTag(_ raw: String?) -> String {
        let low = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch low {
        case "paid", "จ่ายแล้ว", "จ่ายครบแล้ว": return store.isThai ? "จ่ายแล้ว" : "Paid"
        case "deposit", "มัดจำ": return store.isThai ? "มัดจำ" : "Deposit"
        case "unpaid", "ค้างจ่าย": return store.isThai ? "ค้างจ่าย" : "Unpaid"
        default: return raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
    }

    private func normalizedDeliveryTag(_ raw: String?) -> String {
        let low = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch low {
        case "delivered", "ได้รับแล้ว": return store.isThai ? "ได้รับแล้ว" : "Delivered"
        case "shipping", "กำลังส่ง": return store.isThai ? "กำลังส่ง" : "Shipping"
        case "pre-order", "preorder", "พรีออเดอร์": return store.isThai ? "พรีออเดอร์" : "Pre-order"
        default: return raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อสินค้า" : "Item name", text: $name)
                TextField(store.isThai ? "ราคาซื้อ" : "Buy price", text: $priceText)
                    .keyboardType(.decimalPad)
                TextField(store.isThai ? "ราคาขายต่อ (ถ้าขายแล้ว)" : "Sell price (optional)", text: $sellPriceText)
                    .keyboardType(.decimalPad)
                Toggle(store.isThai ? "ระบุวันที่ซื้อ" : "Specify Purchase Date", isOn: $hasDate)
                if hasDate {
                    DatePicker(store.isThai ? "วันที่ซื้อ" : "Date", selection: $date, displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: store.isThai ? "th_TH" : "en_US"))
                        .environment(\.calendar, Calendar(identifier: (store.isThai && store.useBuddhistEra) ? .buddhist : .gregorian))
                }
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
                TextField(store.isThai ? "หมายเหตุ" : "Note", text: $note, axis: .vertical)
                    .lineLimit(2...)
                if let editing {
                    Section {
                        Button(role: .destructive) {
                            store.deletePurchaseHistory(id: editing.id)
                            dismiss()
                        } label: {
                            Label(store.isThai ? "ลบประวัตินี้" : "Delete Record", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มประวัติการซื้อ" : "New Purchase Record") : (store.isThai ? "แก้ไขประวัติการซื้อ" : "Edit Record"))
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let p = Double(priceText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let sp = Double(sellPriceText.replacingOccurrences(of: ",", with: ""))
                        let pay = paymentStatus.isEmpty ? nil : paymentStatus
                        let del = deliveryStatus.isEmpty ? nil : deliveryStatus
                        let chosenDate: Date? = hasDate ? date : nil
                        if let editing {
                            store.updatePurchaseHistory(id: editing.id, name: name, price: p, sellPrice: sp, date: chosenDate, category: category, note: note, paymentStatus: pay, deliveryStatus: del)
                        } else {
                            store.addPurchaseHistory(name: name, price: p, sellPrice: sp, date: chosenDate, category: category, note: note, paymentStatus: pay, deliveryStatus: del)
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
                    priceText = editing.price.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", editing.price) : String(format: "%.2f", editing.price)
                    if let sp = editing.sellPrice, sp > 0 {
                        sellPriceText = sp.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", sp) : String(format: "%.2f", sp)
                    } else {
                        sellPriceText = ""
                    }
                    if let parsed = KuraDateHelper.parsedDate(from: editing.date) {
                        hasDate = true
                        date = parsed
                    } else {
                        hasDate = false
                        date = Date()
                    }
                    category = editing.category ?? ""
                    paymentStatus = normalizedPaymentTag(editing.paymentStatus)
                    deliveryStatus = normalizedDeliveryTag(editing.deliveryStatus)
                    note = editing.note ?? ""
                }
            }
        }
    }
}
