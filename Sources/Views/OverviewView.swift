import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var onOpenQuickLog: (KuraTxType) -> Void
    var onOpenSplitIncome: () -> Void
    var onNavigatePlan: (Int) -> Void
    var onNavigateSummary: () -> Void

    @State private var selectedMonthKey: String = KuraDateHelper.currentMonthKey()
    @State private var selectedPocketSheetId: String? = nil
    @State private var editingPocket: KuraPocket? = nil
    @State private var showAddPocket: Bool = false
    @State private var showSafeToSpendSheet: Bool = false
    @State private var showQuickPresetEditor: Bool = false
    @State private var editingTx: KuraTransaction? = nil

    @State private var showHiddenPockets: Bool = false
    @State private var billsDrawerExpanded: Bool = false
    @State private var debtsDrawerExpanded: Bool = false
    @State private var payingBill: KuraBill? = nil

    @State private var activityMode: Int = 0 // 0 = List, 1 = Calendar
    @State private var showAllTxs: Bool = false
    @State private var searchText: String = ""
    @State private var filterPocketId: String = "all"
    @State private var selectedTag: String? = nil

    private var currentMonthKey: String { KuraDateHelper.currentMonthKey() }
    private var isCurrentMonth: Bool { selectedMonthKey == currentMonthKey }

    private var monthTxs: [KuraTransaction] {
        store.sortedTxs.filter { KuraDateHelper.monthKey(from: $0.date) == selectedMonthKey }
    }

    private var monthIncome: Double {
        monthTxs.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
    }

    private var monthExpense: Double {
        monthTxs.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
    }

    private var displayedBalance: Double {
        isCurrentMonth ? store.totalBalance : store.historicalBalance(forMonthKey: selectedMonthKey)
    }

    private var displayedPockets: [KuraPocket] {
        showHiddenPockets ? store.state.pockets : store.visiblePockets
    }

    private var hiddenPocketsCount: Int {
        store.state.pockets.filter { $0.hidden ?? false }.count
    }

    private var filteredTxs: [KuraTransaction] {
        let base = showAllTxs ? store.sortedTxs : monthTxs
        return base.filter { tx in
            if filterPocketId != "all" && tx.pocketId != filterPocketId && tx.toPocketId != filterPocketId {
                return false
            }
            if let tag = selectedTag {
                let hay = (tx.title + " " + (tx.note ?? "")).lowercased()
                if !hay.contains(tag.lowercased()) { return false }
            }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !q.isEmpty {
                let hay = (tx.title + " " + (tx.note ?? "") + " " + store.pocketName(for: tx.pocketId)).lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    private var groupedByDate: [(date: String, txs: [KuraTransaction])] {
        let limit = showAllTxs ? 120 : 30
        let slice = Array(filteredTxs.prefix(limit))
        var order: [String] = []
        var map: [String: [KuraTransaction]] = [:]
        for tx in slice {
            if map[tx.date] == nil { order.append(tx.date) }
            map[tx.date, default: []].append(tx)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            KuraAmbientBackdrop()

            VStack(spacing: 0) {
                KuraTopHeaderBar(
                    primaryTitle: store.isThai ? "บันทึก" : "Log",
                    primaryIcon: "plus",
                    onPrimaryAction: { onOpenQuickLog(.expense) }
                )

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        heroBalanceCard
                        quickActionRow
                        if !store.state.presets.isEmpty {
                            quickPresetsRow
                        }
                        pocketsGridSection
                        expandableBillsDrawer
                        expandableDebtsDrawer
                        activitySection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
                .refreshable {
                    if store.hasCloudSync {
                        await store.pullFromGoogleSheet()
                    }
                }
            }
        }
        .sheet(isPresented: $showSafeToSpendSheet) {
            KuraSafeToSpendSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAddPocket) {
            PocketEditorSheet()
                .environmentObject(store)
        }
        .sheet(item: $editingPocket) { pocket in
            PocketEditorSheet(editing: pocket)
                .environmentObject(store)
        }
        .sheet(isPresented: Binding(
            get: { selectedPocketSheetId != nil },
            set: { if !$0 { selectedPocketSheetId = nil } }
        )) {
            if let pid = selectedPocketSheetId {
                PocketDetailSheet(pocketId: pid)
                    .environmentObject(store)
            }
        }
        .sheet(item: $editingTx) { tx in
            QuickLogSheet(editing: tx)
                .environmentObject(store)
        }
        .sheet(isPresented: $showQuickPresetEditor) {
            QuickPresetManagerSheet()
                .environmentObject(store)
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
    }

    // MARK: - 1. Hero Balance Card (Liquid Glass)

    private var heroBalanceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top Month Nav + ดูสรุป
            HStack {
                HStack(spacing: 6) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedMonthKey = KuraDateHelper.monthKey(offsetBy: -1, from: selectedMonthKey)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                            .frame(width: 26, height: 26)
                            .kuraLiquidCircle(interactive: true)
                    }
                    .buttonStyle(.plain)

                    Text(KuraDateHelper.monthDisplay(selectedMonthKey, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 4)

                    Button {
                        if !isCurrentMonth {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                selectedMonthKey = KuraDateHelper.monthKey(offsetBy: 1, from: selectedMonthKey)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isCurrentMonth ? Color.secondary.opacity(0.35) : Color.primary)
                            .frame(width: 26, height: 26)
                            .kuraLiquidCircle(interactive: !isCurrentMonth)
                    }
                    .buttonStyle(.plain)
                    .disabled(isCurrentMonth)
                }

                Spacer()

                Button {
                    onNavigateSummary()
                } label: {
                    HStack(spacing: 4) {
                        Text(store.isThai ? "ดูสรุป" : "Summary")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(store.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .kuraLiquidCapsule(tint: store.accentColor.opacity(0.14), interactive: true)
                }
                .buttonStyle(.plain)
            }

            // Total Balance (Double-tap to hide)
            VStack(alignment: .leading, spacing: 2) {
                Text(isCurrentMonth
                     ? (store.isThai ? "ยอดเงินคงเหลือรวม" : "Total Balance")
                     : (store.isThai ? "ยอดคงเหลือสิ้นเดือน" : "End-of-Month Balance"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(KuraDateHelper.formatMoney(displayedBalance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.togglePrivacy()
                }
            }

            // Income / Expense Row
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.left")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.green)
                        .frame(width: 22, height: 22)
                        .background(Color.green.opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.isThai ? "รายรับ" : "Income")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(KuraDateHelper.formatMoney(monthIncome, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .kuraLiquidGlass(cornerRadius: 14, tint: Color.green.opacity(0.06), interactive: false)

                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.red)
                        .frame(width: 22, height: 22)
                        .background(Color.red.opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.isThai ? "รายจ่าย" : "Expense")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(KuraDateHelper.formatMoney(monthExpense, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .kuraLiquidGlass(cornerRadius: 14, tint: Color.red.opacity(0.06), interactive: false)
            }

            // Tappable Safe-to-Spend Pill -> opens 5-mode settings sheet
            Button {
                showSafeToSpendSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.isThai ? "ใช้ได้ปลอดภัย" : "Safe-to-Spend")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(store.safeToSpendModeLabel)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(KuraDateHelper.formatMoney(store.safeToSpendDisplayAmount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        Text(store.safeToSpendUnitLabel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .kuraLiquidCapsule(tint: store.accentColor.opacity(0.10), interactive: true)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .kuraCardGlass(cornerRadius: 26, tint: store.accentColor.opacity(0.06))
    }

    // MARK: - 2. Action Buttons & Quick Presets

    private var quickActionRow: some View {
        HStack(spacing: 8) {
            Button {
                onOpenQuickLog(.transfer)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.caption.weight(.bold))
                    Text(store.isThai ? "ย้ายเงิน" : "Transfer")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .kuraLiquidCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Button {
                onOpenSplitIncome()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chart.pie.fill")
                        .font(.caption.weight(.bold))
                    Text(store.isThai ? "แบ่งเงิน" : "Split")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .kuraLiquidCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Button {
                showQuickPresetEditor = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.accentColor)
                    Text(store.isThai ? "ตั้งค่าด่วน" : "Presets")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .kuraLiquidCapsule(interactive: true)
            }
            .buttonStyle(.plain)
        }
    }

    private var quickPresetsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.state.presets) { pr in
                    let txType = KuraTxType(rawValue: pr.type) ?? .expense
                    Button {
                        store.logTransaction(title: pr.label, amount: pr.amount, type: txType, pocketId: pr.pocketId, note: "Preset")
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill")
                                .font(.caption2)
                                .foregroundStyle(store.accentColor)
                            Text(pr.label)
                                .font(.caption.weight(.semibold))
                            Text(KuraDateHelper.formatMoney(pr.amount, hideDecimals: true, masked: store.state.privacy))
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .kuraLiquidCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 3. 3-Column Glowing-Rim Liquid Glass Pockets Grid

    private var pocketsGridSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.isThai ? "กระเป๋าเงิน" : "Pockets")
                    .font(.headline)
                Text("(\(displayedPockets.count))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()

                if hiddenPocketsCount > 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showHiddenPockets.toggle()
                        }
                    } label: {
                        Label(
                            showHiddenPockets
                                ? (store.isThai ? "ซ่อนที่ปิดไว้" : "Hide")
                                : (store.isThai ? "ที่ซ่อน (\(hiddenPocketsCount))" : "Hidden (\(hiddenPocketsCount))"),
                            systemImage: showHiddenPockets ? "eye.slash" : "eye"
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .kuraLiquidCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    showAddPocket = true
                } label: {
                    Label(store.isThai ? "เพิ่ม" : "Add", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .kuraLiquidCapsule(tint: store.accentColor.opacity(0.14), interactive: true)
                }
                .buttonStyle(.plain)
            }

            let columns = Array(repeating: GridItem(.flexible(), spacing: 9), count: 3)
            LazyVGrid(columns: columns, spacing: 9) {
                ForEach(displayedPockets) { pocket in
                    pocketGridCard(pocket)
                }
            }
        }
    }

    private func pocketGridCard(_ pocket: KuraPocket) -> some View {
        let pColor = Color(hex: pocket.color)
        let pct = store.totalBalance > 0 ? max(0, min(100, Int((pocket.balance / store.totalBalance) * 100))) : 0
        let isHidden = pocket.hidden ?? false

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: kuraSFSymbol(for: pocket.icon, pocketName: pocket.name))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(pColor)
                    .frame(width: 24, height: 24)
                    .background(pColor.opacity(0.18), in: Circle())

                Spacer(minLength: 2)

                Button {
                    store.togglePocketHidden(id: pocket.id)
                } label: {
                    Image(systemName: isHidden ? "eye.slash" : "eye")
                        .font(.system(size: 10))
                        .foregroundStyle(isHidden ? store.accentColor : Color.secondary.opacity(0.75))
                }
                .buttonStyle(.plain)

                Button {
                    editingPocket = pocket
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text(pocket.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(pocket.balance < 0 ? .red : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            HStack {
                Text("\(pct)%")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(pColor)
                Spacer()
                if isHidden {
                    Text(store.isThai ? "ซ่อน" : "Hidden")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kuraCardGlass(cornerRadius: 18, tint: pColor.opacity(0.08), interactive: true, borderColor: pColor.opacity(0.55))
        .shadow(color: pColor.opacity(scheme == .dark ? 0.22 : 0.10), radius: 7, y: 2)
        .opacity(isHidden ? 0.62 : 1.0)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture {
            selectedPocketSheetId = pocket.id
        }
    }

    // MARK: - 4. Expandable Home Drawers (Bills & Debts)

    private var expandableBillsDrawer: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    billsDrawerExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.fill")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                        .frame(width: 30, height: 30)
                        .background(Color.orange.opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "บิลที่รอตัดรอบนี้" : "Upcoming Bills This Month")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(store.isThai
                             ? "ค้างจ่าย \(store.unpaidMonthlyBillsCount) รายการ"
                             : "\(store.unpaidMonthlyBillsCount) unpaid bills")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(KuraDateHelper.formatMoney(store.unpaidMonthlyBillsTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                    Image(systemName: billsDrawerExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if billsDrawerExpanded {
                Divider().padding(.horizontal, 14)
                VStack(spacing: 8) {
                    if store.unpaidMonthlyBills.isEmpty {
                        Text(store.isThai ? "จ่ายบิลรายเดือนครบหมดแล้ว!" : "All monthly bills paid!")
                            .font(.caption)
                            .foregroundStyle(.green)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(store.unpaidMonthlyBills.prefix(6)) { bill in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bill.name)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Text(store.isThai ? "วันที่ \(bill.dueDay) · \(store.pocketName(for: bill.pocketId))" : "Day \(bill.dueDay) · \(store.pocketName(for: bill.pocketId))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                Button {
                                    payingBill = bill
                                } label: {
                                    Text(store.isThai ? "จ่าย" : "Pay")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .kuraLiquidCapsule(tint: .green, interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 4)
                        }
                    }

                    Button {
                        onNavigatePlan(0)
                    } label: {
                        Text(store.isThai ? "จัดการบิลทั้งหมด ›" : "Manage All Bills ›")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(store.accentColor)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 6)
            }
        }
        .kuraCardGlass(cornerRadius: 20)
    }

    private var expandableDebtsDrawer: some View {
        let activeDebts = store.state.debts.filter { !$0.isSettled }
        return VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    debtsDrawerExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.left.arrow.right.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(store.debtsNetSummary >= 0 ? .green : .red)
                        .frame(width: 30, height: 30)
                        .background((store.debtsNetSummary >= 0 ? Color.green : Color.red).opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "หนี้ค้างชำระ & รอรับคืน" : "Active Debts & Receivables")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(store.isThai
                             ? "\(store.activeDebtsCount) รายการที่ยังเปิดอยู่"
                             : "\(store.activeDebtsCount) active items")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text((store.debtsNetSummary >= 0 ? "+" : "") + KuraDateHelper.formatMoney(store.debtsNetSummary, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(store.debtsNetSummary >= 0 ? .green : .red)
                    Image(systemName: debtsDrawerExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if debtsDrawerExpanded {
                Divider().padding(.horizontal, 14)
                VStack(spacing: 8) {
                    if activeDebts.isEmpty {
                        Text(store.isThai ? "ไม่มีหนี้สินค้างชำระ" : "No active debts")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(activeDebts.prefix(5)) { debt in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(debt.direction == "owed" ? Color.green : Color.red)
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(debt.name)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Text(debt.direction == "owed"
                                         ? (store.isThai ? "รอรับคืน" : "Receivable")
                                         : (store.isThai ? "หนี้ค้างจ่าย" : "Owe"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(debt.direction == "owed" ? .green : .red)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 4)
                        }
                    }

                    Button {
                        onNavigatePlan(2)
                    } label: {
                        Text(store.isThai ? "ไปที่หน้าจัดการหนี้สิน ›" : "Open Debt Manager ›")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(store.accentColor)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 6)
            }
        }
        .kuraCardGlass(cornerRadius: 20)
    }

    // MARK: - 5. Activity Section (List | Calendar, Search, Filters, Inline Edit/Delete)

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.isThai ? "ความเคลื่อนไหว" : "Activity")
                    .font(.headline)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showAllTxs.toggle()
                    }
                } label: {
                    Text(showAllTxs
                         ? (store.isThai ? "เฉพาะเดือนนี้" : "This Month")
                         : (store.isThai ? "ดูทั้งหมด" : "View All"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(store.accentColor)
                }
                .buttonStyle(.plain)
            }

            KuraSegmentedPill(
                selection: $activityMode,
                items: [
                    (0, store.isThai ? "รายการ" : "List", "list.bullet"),
                    (1, store.isThai ? "ปฏิทิน" : "Calendar", "calendar")
                ]
            )

            if activityMode == 1 {
                CalendarOverviewSection(monthKey: selectedMonthKey) { tx in
                    editingTx = tx
                }
            } else {
                // Search + Pocket filter row
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField(store.isThai ? "ค้นหารายการ หรือ #แท็ก..." : "Search title or #tag...", text: $searchText)
                            .font(.subheadline)
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .kuraLiquidCapsule(interactive: false)

                    Menu {
                        Button(store.isThai ? "ทุกกระเป๋า" : "All Pockets") { filterPocketId = "all" }
                        ForEach(store.state.pockets) { p in
                            Button(p.name) { filterPocketId = p.id }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                            Text(filterPocketId == "all" ? (store.isThai ? "กระเป๋า" : "Pocket") : store.pocketName(for: filterPocketId))
                                .lineLimit(1)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(filterPocketId == "all" ? .primary : store.accentColor)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .kuraLiquidCapsule(interactive: true)
                    }
                }

                // #Tag filter chips
                if !store.allHashtags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(store.allHashtags, id: \.self) { tag in
                                let active = selectedTag == tag
                                Button {
                                    selectedTag = active ? nil : tag
                                } label: {
                                    Text(tag)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(active ? .white : .secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .kuraLiquidCapsule(tint: active ? store.accentColor : nil, interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if groupedByDate.isEmpty {
                    Text(store.isThai ? "ไม่พบรายการในช่วงนี้" : "No transactions found")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .kuraCardGlass(cornerRadius: 20)
                } else {
                    ForEach(groupedByDate, id: \.date) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(KuraDateHelper.displayDateHeader(group.date, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(.leading, 4)

                            VStack(spacing: 0) {
                                ForEach(Array(group.txs.enumerated()), id: \.element.id) { idx, tx in
                                    transactionRow(tx)
                                    if idx < group.txs.count - 1 {
                                        Divider().padding(.leading, 52)
                                    }
                                }
                            }
                            .kuraCardGlass(cornerRadius: 20)
                        }
                    }
                }
            }
        }
    }

    private func transactionRow(_ tx: KuraTransaction) -> some View {
        let isInc = tx.type == "income"
        let isTrf = tx.type == "transfer"
        let iconColor: Color = isInc ? .green : (isTrf ? .blue : .red)
        let iconName = isInc ? "arrow.down.left" : (isTrf ? "arrow.left.arrow.right" : "arrow.up.right")
        let timeStr = KuraDateHelper.formatTime(tx.time, use24Hour: store.use24HourTime)
        let pocketSubtitle = isTrf
            ? "\(store.pocketName(for: tx.pocketId)) → \(store.pocketName(for: tx.toPocketId))"
            : store.pocketName(for: tx.pocketId)

        return HStack(spacing: 10) {
            Button {
                editingTx = tx
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(iconColor.opacity(0.16))
                        .frame(width: 34, height: 34)
                        .overlay(
                            Image(systemName: iconName)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(iconColor)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(tx.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text(pocketSubtitle)
                                .lineLimit(1)
                            if let timeStr {
                                Text("· \(timeStr)")
                            }
                            if let note = tx.note, !note.isEmpty {
                                Text("· \(note)")
                                    .lineLimit(1)
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    Text((isInc ? "+" : (isTrf ? "" : "-")) + KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(isInc ? .green : (isTrf ? .blue : .primary))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Inline Pencil & Trash (exact Kura Web v4 interaction)
            Button {
                editingTx = tx
            } label: {
                Image(systemName: "pencil")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)

            Button(role: .destructive) {
                store.deleteTransaction(id: tx.id)
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.red.opacity(0.8))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

/// Quick Preset Manager Sheet (opened from `ตั้งค่าด่วน` on Home or Settings).
struct QuickPresetManagerSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    @State private var editingPreset: KuraPreset? = nil
    @State private var showAddForm: Bool = false

    var body: some View {
        NavigationStack {
            List {
                if store.state.presets.isEmpty {
                    Text(store.isThai ? "ยังไม่มีปุ่มลัดด่วน กด + ด้านบนเพื่อสร้าง" : "No quick presets yet. Tap + to create one.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.state.presets) { pr in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pr.label)
                                    .font(.subheadline.weight(.semibold))
                                Text("\(store.pocketName(for: pr.pocketId)) · \(KuraTxType(rawValue: pr.type)?.label(isThai: store.isThai) ?? pr.type)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(KuraDateHelper.formatMoney(pr.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            Button {
                                editingPreset = pr
                            } label: {
                                Image(systemName: "pencil")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 6)
                            Button(role: .destructive) {
                                store.deletePreset(id: pr.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 4)
                        }
                    }
                }
            }
            .navigationTitle(store.isThai ? "จัดการปุ่มลัดด่วน" : "Quick Presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ปิด" : "Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddForm = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddForm) {
                QuickPresetEditorForm()
                    .environmentObject(store)
            }
            .sheet(item: $editingPreset) { pr in
                QuickPresetEditorForm(editing: pr)
                    .environmentObject(store)
            }
        }
    }
}

struct QuickPresetEditorForm: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraPreset? = nil

    @State private var label: String = ""
    @State private var amountText: String = ""
    @State private var type: KuraTxType = .expense
    @State private var pocketId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(store.isThai ? "ชื่อปุ่มลัด (เช่น กาแฟ, BTS)" : "Preset label", text: $label)
                TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                Picker(store.isThai ? "ประเภท" : "Type", selection: $type) {
                    Text(store.isThai ? "รายจ่าย" : "Expense").tag(KuraTxType.expense)
                    Text(store.isThai ? "รายรับ" : "Income").tag(KuraTxType.income)
                }
                .pickerStyle(.segmented)
                Picker(store.isThai ? "กระเป๋าเงิน" : "Pocket", selection: $pocketId) {
                    ForEach(store.state.pockets) { p in
                        Text(p.name).tag(p.id)
                    }
                }
            }
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มปุ่มลัด" : "New Preset") : (store.isThai ? "แก้ไขปุ่มลัด" : "Edit Preset"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                        if amt > 0, !pocketId.isEmpty {
                            if let editing {
                                store.updatePreset(id: editing.id, label: label, amount: amt, pocketId: pocketId, type: type)
                            } else {
                                store.addPreset(label: label, amount: amt, pocketId: pocketId, type: type)
                            }
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                }
            }
            .onAppear {
                if let editing {
                    label = editing.label
                    amountText = String(format: "%.0f", editing.amount)
                    type = KuraTxType(rawValue: editing.type) ?? .expense
                    pocketId = editing.pocketId
                } else {
                    pocketId = store.state.pockets.first?.id ?? ""
                }
            }
        }
    }
}
