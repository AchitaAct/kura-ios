import SwiftUI
import UIKit

struct OverviewView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var popToTopTrigger: Int = 0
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
    @State private var activeStackPocketId: String? = nil
    @State private var billsDrawerExpanded: Bool = false
    @State private var debtsDrawerExpanded: Bool = false
    @State private var payingBill: KuraBill? = nil

    @State private var activityMode: Int = 0 // 0 = List, 1 = Calendar
    @State private var showAllTxs: Bool = false
    @State private var searchText: String = ""
    @State private var filterPocketId: String = "all"
    @State private var selectedTag: String? = nil
    @State private var currentPage: Int = 1
    @State private var showTagManager: Bool = false
    @State private var pendingDeleteTx: KuraTransaction? = nil
    private let pageSize: Int = 12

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

    private var pocketViewIcon: String {
        switch store.pocketViewStyle {
        case "stack": return "square.stack.fill"
        case "list": return "list.bullet"
        default: return "rectangle.split.3x1"
        }
    }

    private func extractHashtags(from text: String) -> Set<String> {
        var tags = Set<String>()
        var current: String? = nil
        let stopChars = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.;:!?()[]{}\"'"))
        for scalar in text.unicodeScalars {
            if scalar == "#" {
                if let c = current, c.count > 1 { tags.insert(c.lowercased()) }
                current = "#"
            } else if let c = current {
                if stopChars.contains(scalar) {
                    if c.count > 1 { tags.insert(c.lowercased()) }
                    current = nil
                } else {
                    current = c + String(scalar)
                }
            }
        }
        if let c = current, c.count > 1 { tags.insert(c.lowercased()) }
        return tags
    }

    private func normalizeForSmartSearch(_ s: String) -> String {
        // Strip Thai tone marks (U+0E48..U+0E4C) for typo-tolerant matching
        let filtered = s.lowercased().unicodeScalars.filter { $0.value < 0x0E48 || $0.value > 0x0E4C }
        return String(String.UnicodeScalarView(filtered))
    }

    private func thaiMonthAliases(for dateStr: String) -> String {
        let parts = dateStr.split(separator: "-")
        guard parts.count >= 2, let m = Int(parts[1]) else { return "" }
        let thShort = ["", "ม.ค.", "ก.พ.", "มี.ค.", "เม.ย.", "พ.ค.", "มิ.ย.", "ก.ค.", "ส.ค.", "ก.ย.", "ต.ค.", "พ.ย.", "ธ.ค."]
        let thFull = ["", "มกราคม", "กุมภาพันธ์", "มีนาคม", "เมษายน", "พฤษภาคม", "มิถุนายน", "กรกฎาคม", "สิงหาคม", "กันยายน", "ตุลาคม", "พฤศจิกายน", "ธันวาคม"]
        let enShort = ["", "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard m >= 1 && m <= 12 else { return "" }
        let dayPart = parts.count >= 3 ? "\(parts[2])/\(parts[1])" : ""
        return "\(thShort[m]) \(thFull[m]) \(enShort[m]) \(dayPart)"
    }

    private func matchesSmartToken(_ token: String, tx: KuraTransaction, hayNorm: String, hayCompact: String, tags: Set<String>) -> Bool {
        if token.hasPrefix("#") && token.count > 1 {
            return tags.contains(token.lowercased())
        }
        // Amount range / comparison operators: >100, >=100, <50, <=50, 100-300
        if token.hasPrefix(">="), let v = Double(token.dropFirst(2)) { return tx.amount >= v }
        if token.hasPrefix("<="), let v = Double(token.dropFirst(2)) { return tx.amount <= v }
        if token.hasPrefix(">"), let v = Double(token.dropFirst(1)) { return tx.amount > v }
        if token.hasPrefix("<"), let v = Double(token.dropFirst(1)) { return tx.amount < v }
        if token.contains("-") && !token.hasPrefix("-") {
            let bounds = token.split(separator: "-")
            if bounds.count == 2, let lo = Double(bounds[0]), let hi = Double(bounds[1]) {
                return tx.amount >= min(lo, hi) && tx.amount <= max(lo, hi)
            }
        }
        // Type aliases
        if token == "รายรับ" || token == "income" { return tx.type == "income" }
        if token == "รายจ่าย" || token == "expense" { return tx.type == "expense" }
        if token == "โอน" || token == "transfer" { return tx.type == "transfer" }

        let normTok = normalizeForSmartSearch(token)
        let compactTok = normTok.replacingOccurrences(of: " ", with: "")
        return hayNorm.contains(normTok) || (!compactTok.isEmpty && hayCompact.contains(compactTok))
    }

    private var filteredTxs: [KuraTransaction] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Auto-search across all history when user types a query (Google-style)
        let base = (showAllTxs || !q.isEmpty) ? store.sortedTxs : monthTxs
        let queryTokens = q.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return base.filter { tx in
            if filterPocketId != "all" && tx.pocketId != filterPocketId && tx.toPocketId != filterPocketId {
                return false
            }
            let combinedText = tx.title + " " + (tx.note ?? "")
            let txTags = extractHashtags(from: combinedText)
            if let tag = selectedTag {
                if !txTags.contains(tag.lowercased()) { return false }
            }
            if !queryTokens.isEmpty {
                let toName = tx.toPocketId.map { store.pocketName(for: $0) } ?? ""
                let amtInt = String(Int(tx.amount))
                let amtDec = String(format: "%.2f", tx.amount)
                let rawHay = [
                    tx.title,
                    tx.note ?? "",
                    store.pocketName(for: tx.pocketId),
                    toName,
                    tx.date,
                    thaiMonthAliases(for: tx.date),
                    amtInt,
                    amtDec
                ].joined(separator: " ")
                let hayNorm = normalizeForSmartSearch(rawHay)
                let hayCompact = hayNorm.replacingOccurrences(of: " ", with: "")
                for rawTok in queryTokens {
                    if rawTok.hasPrefix("-") && rawTok.count > 1 {
                        let negTok = String(rawTok.dropFirst())
                        if matchesSmartToken(negTok, tx: tx, hayNorm: hayNorm, hayCompact: hayCompact, tags: txTags) {
                            return false
                        }
                    } else {
                        if !matchesSmartToken(rawTok, tx: tx, hayNorm: hayNorm, hayCompact: hayCompact, tags: txTags) {
                            return false
                        }
                    }
                }
            }
            return true
        }
    }

    private var totalPages: Int {
        max(1, Int(ceil(Double(filteredTxs.count) / Double(pageSize))))
    }

    private var safeCurrentPage: Int {
        min(max(1, currentPage), totalPages)
    }

    private var paginatedTxs: [KuraTransaction] {
        let start = (safeCurrentPage - 1) * pageSize
        guard start < filteredTxs.count else { return [] }
        let end = min(filteredTxs.count, start + pageSize)
        return Array(filteredTxs[start..<end])
    }

    private var groupedByDate: [(date: String, txs: [KuraTransaction])] {
        var order: [String] = []
        var map: [String: [KuraTransaction]] = [:]
        for tx in filteredTxs {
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

                ScrollViewReader { proxy in
                    List {
                        Color.clear
                            .frame(height: 2)
                            .id("home_top_anchor")
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

                        groundedEditorialHero
                            .kuraPlainListRow(insets: EdgeInsets(top: 6, leading: 16, bottom: 18, trailing: 16))

                        quickActionRow
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 18, trailing: 16))

                        if !store.state.presets.isEmpty {
                            quickPresetsRow
                                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 18, trailing: 16))
                        }

                        pocketsSection
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 18, trailing: 16))

                        expandableBillsDrawer
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 18, trailing: 16))

                        expandableDebtsDrawer
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 18, trailing: 16))

                        activityHeaderAndFilters
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 12, trailing: 16))

                        if activityMode == 0 {
                            if groupedByDate.isEmpty {
                                Text(store.isThai ? "ไม่พบรายการในช่วงนี้" : "No transactions found")
                                    .font(store.appFont(size: 14, weight: .regular))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(24)
                                    .kuraCardGlass(cornerRadius: 18)
                                    .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 14, trailing: 16))
                            } else {
                                ForEach(groupedByDate, id: \.date) { group in
                                    dailyHeaderRow(dateStr: group.date, txs: group.txs)
                                        .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))

                                    ForEach(Array(group.txs.enumerated()), id: \.element.id) { idx, tx in
                                        let isLast = (idx == group.txs.count - 1)
                                        transactionRow(tx)
                                            .kuraGroupedCardRow(
                                                isFirst: false,
                                                isLast: isLast,
                                                cornerRadius: 18,
                                                scheme: scheme
                                            )
                                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                                Button(role: .destructive) {
                                                    pendingDeleteTx = tx
                                                } label: {
                                                    Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                                                }
                                                .tint(.red)
                                            }
                                    }

                                    Color.clear
                                        .frame(height: 12)
                                        .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                }
                            }
                        }

                        Color.clear
                            .frame(height: 92)
                            .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .clipped()
                    .onChange(of: popToTopTrigger) { _, _ in
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo("home_top_anchor", anchor: .top)
                        }
                    }
                    .refreshable {
                        if store.hasCloudSync {
                            await store.pullFromGoogleSheet()
                        }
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
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingPocket) { pocket in
            PocketEditorSheet(editing: pocket)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: Binding(
            get: { selectedPocketSheetId != nil },
            set: { if !$0 { selectedPocketSheetId = nil } }
        )) {
            if let pid = selectedPocketSheetId {
                PocketDetailSheet(pocketId: pid)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: $editingTx) { tx in
            QuickLogSheet(editing: tx)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showQuickPresetEditor) {
            QuickPresetManagerSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTagManager) {
            TagManagerSheet()
                .environmentObject(store)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: searchText) { _, _ in currentPage = 1 }
        .onChange(of: filterPocketId) { _, _ in currentPage = 1 }
        .onChange(of: selectedTag) { _, _ in currentPage = 1 }
        .onChange(of: selectedMonthKey) { _, _ in currentPage = 1 }
        .onChange(of: showAllTxs) { _, _ in currentPage = 1 }
        .alert(
            store.isThai ? "ยืนยันลบรายการนี้?" : "Delete Transaction?",
            isPresented: Binding(get: { pendingDeleteTx != nil }, set: { if !$0 { pendingDeleteTx = nil } })
        ) {
            Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeleteTx = nil }
            Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                if let tx = pendingDeleteTx {
                    store.deleteTransaction(id: tx.id)
                }
                pendingDeleteTx = nil
            }
        } message: {
            if let tx = pendingDeleteTx {
                Text(store.isThai
                     ? "ต้องการลบ \"\(tx.title)\" ยอด \(KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: false)) ใช่หรือไม่?"
                     : "Delete \"\(tx.title)\" (\(KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: false)))?")
            }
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

    // MARK: - 1. Grounded Editorial Balance Header (Style 3 — No Floating Black Slab)

    private var groundedEditorialHero: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Month selector + ดูสรุป
            HStack {
                HStack(spacing: 6) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedMonthKey = KuraDateHelper.monthKey(offsetBy: -1, from: selectedMonthKey)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(store.appFont(size: 12, weight: .bold))
                            .foregroundStyle(.primary)
                            .frame(width: 26, height: 26)
                            .kuraLiquidCircle(interactive: true)
                    }
                    .buttonStyle(.plain)

                    Text(KuraDateHelper.monthDisplay(selectedMonthKey, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    Button {
                        if !isCurrentMonth {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                selectedMonthKey = KuraDateHelper.monthKey(offsetBy: 1, from: selectedMonthKey)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(store.appFont(size: 12, weight: .bold))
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
                    HStack(spacing: 3) {
                        Text(store.isThai ? "ดูสรุป" : "Summary")
                            .font(store.appFont(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(store.appFont(size: 11, weight: .bold))
                    }
                    .foregroundStyle(store.accentColor)
                }
                .buttonStyle(.plain)
            }

            // Open-Canvas Apple Wallet Editorial Balance Hero (double-tap to hide)
            VStack(alignment: .leading, spacing: 4) {
                Text(isCurrentMonth
                     ? (store.isThai ? "ยอดเงินคงเหลือรวม" : "Total Balance")
                     : (store.isThai ? "ยอดคงเหลือสิ้นเดือน" : "End-of-Month Balance"))
                    .font(store.appFont(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                KuraFlipPrivacyText(
                    text: KuraDateHelper.formatMoney(displayedBalance, hideDecimals: store.state.hideDecimals, masked: false),
                    isHidden: store.state.privacy,
                    font: store.appFont(size: 42, weight: .bold),
                    color: Color.primary
                )
            }
            .padding(.top, 2)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
                    store.togglePrivacy()
                }
            }

            // Open-Canvas Inline Income / Expense Metrics (Hairline Divider, Zero Box Clutter)
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.left")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(hex: "#10B981"))
                        Text(store.isThai ? "รายรับเดือนนี้" : "Income")
                            .font(store.appFont(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    KuraFlipPrivacyText(
                        text: KuraDateHelper.formatMoney(monthIncome, hideDecimals: store.state.hideDecimals, masked: false),
                        isHidden: store.state.privacy,
                        font: store.appFont(size: 16, weight: .bold),
                        color: Color(hex: "#10B981")
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()
                    .frame(height: 28)
                    .opacity(0.45)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.red)
                        Text(store.isThai ? "รายจ่ายเดือนนี้" : "Expense")
                            .font(store.appFont(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    KuraFlipPrivacyText(
                        text: KuraDateHelper.formatMoney(monthExpense, hideDecimals: store.state.hideDecimals, masked: false),
                        isHidden: store.state.privacy,
                        font: store.appFont(size: 16, weight: .bold),
                        color: Color.red
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 2)

            Divider()
                .opacity(0.35)

            // Tappable Safe-to-Spend Row (Open Canvas, Single Interactive Control)
            Button {
                showSafeToSpendSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(store.appFont(size: 13, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.isThai ? "ใช้ได้ปลอดภัย" : "Safe-to-Spend")
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(store.safeToSpendModeLabel)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        KuraFlipPrivacyText(
                            text: KuraDateHelper.formatMoney(store.safeToSpendDisplayAmount, hideDecimals: store.state.hideDecimals, masked: false),
                            isHidden: store.state.privacy,
                            font: store.appFont(size: 16, weight: .bold),
                            color: Color.primary
                        )
                        Text(store.safeToSpendUnitLabel)
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "slider.horizontal.3")
                        .font(store.appFont(size: 11, weight: .regular))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    // MARK: - 2. Quick Actions & Presets

    private var quickActionRow: some View {
        HStack(spacing: 8) {
            Button {
                onOpenQuickLog(.transfer)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(store.appFont(size: 12, weight: .bold))
                    Text(store.isThai ? "ย้ายเงิน" : "Transfer")
                        .font(store.appFont(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .kuraLiquidCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Button {
                onOpenSplitIncome()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chart.pie.fill")
                        .font(store.appFont(size: 12, weight: .bold))
                    Text(store.isThai ? "แบ่งเงิน" : "Split")
                        .font(store.appFont(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .kuraLiquidCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Button {
                showQuickPresetEditor = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill")
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(store.accentColor)
                    Text(store.isThai ? "ปุ่มลัด" : "Presets")
                        .font(store.appFont(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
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
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(store.accentColor)
                            Text(pr.label)
                                .font(store.appFont(size: 12, weight: .semibold))
                            Text(KuraDateHelper.formatMoney(pr.amount, hideDecimals: true, masked: store.state.privacy))
                                .font(store.appFont(size: 11, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .kuraCardGlass(cornerRadius: 99)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 3. Pockets Section with Icon-Only 3-View Switcher (Horizontal Kyoto Spine / Apple Wallet Stack / Bank List)

    private var pocketsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(store.isThai ? "กระเป๋าเงิน" : "Pockets")
                    .font(store.appFont(size: 17, weight: .bold))
                Text("(\(displayedPockets.count))")
                    .font(store.appFont(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)

                Spacer()

                if hiddenPocketsCount > 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showHiddenPockets.toggle()
                        }
                    } label: {
                        Image(systemName: showHiddenPockets ? "eye.slash" : "eye")
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(showHiddenPockets ? store.accentColor : Color.secondary)
                            .frame(width: 30, height: 30)
                            .kuraLiquidCircle(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(store.isThai ? "แสดงกระเป๋าที่ซ่อน" : "Toggle hidden pockets")
                }

                // Icon-only Native Segmented Slider (Zero text, Apple iOS 26 sliding Liquid Glass pill)
                Picker("", selection: $store.pocketViewStyle) {
                    Image(systemName: "rectangle.split.3x1").tag("horizontal")
                    Image(systemName: "square.stack.fill").tag("stack")
                    Image(systemName: "list.bullet").tag("list")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 118)
                .accessibilityLabel(store.isThai ? "สลับมุมมองกระเป๋าเงิน" : "Switch pocket layout")

                Button {
                    showAddPocket = true
                } label: {
                    Image(systemName: "plus")
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(store.accentColor)
                        .frame(width: 30, height: 30)
                        .kuraLiquidCircle(tint: store.accentColor.opacity(0.12), interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.isThai ? "เพิ่มกระเป๋าเงิน" : "Add pocket")
            }

            if displayedPockets.isEmpty {
                Text(store.isThai ? "ยังไม่มีกระเป๋าเงิน กด + เพื่อสร้าง" : "No pockets yet. Tap + to create one.")
                    .font(store.appFont(size: 14, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(20)
                    .kuraCardGlass(cornerRadius: 18)
            } else {
                switch store.pocketViewStyle {
                case "stack":
                    pocketWalletStackView
                case "list":
                    pocketBankListView
                default:
                    pocketHorizontalSpineView
                }
            }
        }
    }

    // View A: Horizontal Kyoto Notebook-Spine Cards (Style 1 — clean top color strip, zero orphan cards)
    private var pocketHorizontalSpineView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 11) {
                ForEach(displayedPockets) { pocket in
                    let pColor = Color(hex: pocket.color)
                    let pct = store.totalBalance > 0 ? max(0, min(100, Int((pocket.balance / store.totalBalance) * 100))) : 0
                    let isHidden = pocket.hidden ?? false

                    VStack(alignment: .leading, spacing: 0) {
                        // Top Kyoto Notebook Color Spine
                        Rectangle()
                            .fill(pColor)
                            .frame(height: 4)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: kuraSFSymbol(for: pocket.icon, pocketName: pocket.name))
                                    .font(store.appFont(size: 12, weight: .bold))
                                    .foregroundStyle(pColor)
                                    .frame(width: 28, height: 28)
                                    .background(pColor.opacity(0.14), in: Circle())
                                Spacer()
                                Button {
                                    editingPocket = pocket
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(store.appFont(size: 12, weight: .bold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24, height: 24)
                                }
                                .buttonStyle(.plain)
                            }

                            Text(pocket.name)
                                .font(store.appFont(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            Text(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.system(size: 16, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(pocket.balance < 0 ? Color.red : Color.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            HStack {
                                Text("\(pct)%")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(pColor)
                                Spacer()
                                if let goal = pocket.goalTarget, goal > 0 {
                                    let gPct = min(100, Int((pocket.balance / goal) * 100))
                                    Text("\(gPct)%")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(12)
                    }
                    .frame(width: 146)
                    .background(KuraPalette.card(for: scheme))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(KuraPalette.hairline(for: scheme), lineWidth: 0.85)
                    )
                    .shadow(color: scheme == .dark ? Color.clear : Color.black.opacity(0.04), radius: 6, y: 2)
                    .opacity(isHidden ? 0.58 : 1.0)
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .onTapGesture {
                        selectedPocketSheetId = pocket.id
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    // View B: True In-Place Apple Wallet Stack
    // Cards stay in their exact natural order in one unified deck.
    // Tapping ANY card pops/expands it RIGHT WHERE IT SITS, pushing cards below smoothly apart.
    private var pocketWalletStackView: some View {
        let pockets = displayedPockets
        let expandedId = activeStackPocketId
        let collapsedPeek: CGFloat = 58
        let expandedHeight: CGFloat = 158
        let expandedGapBelow: CGFloat = 14

        // Compute dynamic Y offset for each card so the tapped card rises in-place
        let offsets: [CGFloat] = {
            var ys: [CGFloat] = []
            var cursor: CGFloat = 0
            for (idx, p) in pockets.enumerated() {
                ys.append(cursor)
                if expandedId == p.id {
                    cursor += expandedHeight + (idx == pockets.count - 1 ? 0 : expandedGapBelow)
                } else {
                    cursor += collapsedPeek
                }
            }
            return ys
        }()

        let totalHeight: CGFloat = {
            guard !pockets.isEmpty else { return 0 }
            let lastIdx = pockets.count - 1
            let lastH: CGFloat = (expandedId == pockets[lastIdx].id) ? expandedHeight : 112
            return offsets[lastIdx] + lastH
        }()

        return ZStack(alignment: .top) {
            ForEach(Array(pockets.enumerated()), id: \.element.id) { idx, pocket in
                let pColor = Color(hex: pocket.color)
                let isExpanded = expandedId == pocket.id
                let isLast = idx == pockets.count - 1
                let pct = store.totalBalance > 0 ? max(0, min(100, Int((pocket.balance / store.totalBalance) * 100))) : 0

                VStack(alignment: .leading, spacing: 0) {
                    // Colored pass lip (always visible & tappable)
                    Rectangle()
                        .fill(pColor)
                        .frame(height: isExpanded ? 6 : 5)

                    VStack(alignment: .leading, spacing: 12) {
                        // Top row (always visible in the peek lip)
                        HStack(spacing: 10) {
                            Image(systemName: kuraSFSymbol(for: pocket.icon, pocketName: pocket.name))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(pColor)
                                .frame(width: 32, height: 32)
                                .background(pColor.opacity(0.16), in: Circle())

                            VStack(alignment: .leading, spacing: 1) {
                                Text(pocket.name)
                                    .font(store.appFont(size: isExpanded ? 16 : 14, weight: .bold))
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                if isExpanded {
                                    Text(store.isThai ? "\(pct)% ของยอดเงินรวม" : "\(pct)% of total balance")
                                        .font(store.appFont(size: 11, weight: .medium))
                                        .foregroundStyle(Color.secondary)
                                        .transition(.opacity)
                                }
                            }

                            Spacer()

                            if !isExpanded {
                                Text(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(store.appFont(size: 14, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(pocket.balance < 0 ? Color.red : Color.primary)
                            } else {
                                Button {
                                    editingPocket = pocket
                                } label: {
                                    Image(systemName: "square.and.pencil")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Color.primary.opacity(0.85))
                                        .frame(width: 34, height: 34)
                                        .background(KuraPalette.canvas(for: scheme), in: Circle())
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .transition(.scale.combined(with: .opacity))
                            }
                        }

                        // Expanded pass body revealed smoothly in-place
                        if isExpanded {
                            HStack(alignment: .firstTextBaseline) {
                                KuraFlipPrivacyText(
                                    text: KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: false),
                                    isHidden: store.state.privacy,
                                    font: store.appFont(size: 26, weight: .bold),
                                    color: pocket.balance < 0 ? Color.red : Color.primary
                                )
                                Spacer()
                                Button {
                                    selectedPocketSheetId = pocket.id
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(store.isThai ? "ดูรายละเอียด" : "Details")
                                            .font(store.appFont(size: 12, weight: .bold))
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(pColor, in: Capsule())
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 11)
                    .padding(.bottom, isExpanded ? 14 : (isLast ? 14 : 52))

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: isExpanded ? expandedHeight : 112, maxHeight: isExpanded ? expandedHeight : 112, alignment: .top)
                .background(
                    ZStack {
                        KuraPalette.card(for: scheme)
                        LinearGradient(
                            colors: [pColor.opacity(isExpanded ? 0.16 : 0.08), Color.clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(isExpanded ? pColor.opacity(0.60) : KuraPalette.hairline(for: scheme), lineWidth: isExpanded ? 1.5 : 0.9)
                )
                .shadow(
                    color: Color.black.opacity(isExpanded ? (scheme == .dark ? 0.45 : 0.14) : (scheme == .dark ? 0.28 : 0.06)),
                    radius: isExpanded ? 14 : 6,
                    y: isExpanded ? 6 : -1
                )
                .scaleEffect(isExpanded ? 1.015 : 1.0, anchor: .top)
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: isExpanded ? .soft : .light).impactOccurred()
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                        activeStackPocketId = isExpanded ? nil : pocket.id
                    }
                }
                .offset(y: offsets[idx])
                .zIndex(isExpanded ? 100 : Double(idx))
            }
        }
        .frame(height: totalHeight, alignment: .top)
        .padding(.vertical, 4)
    }

    // View C: Clean Bank-Style Rows
    private var pocketBankListView: some View {
        VStack(spacing: 0) {
            ForEach(Array(displayedPockets.enumerated()), id: \.element.id) { idx, pocket in
                let pColor = Color(hex: pocket.color)
                let pct = store.totalBalance > 0 ? max(0, min(100, Int((pocket.balance / store.totalBalance) * 100))) : 0

                Button {
                    selectedPocketSheetId = pocket.id
                } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(pColor)
                            .frame(width: 4, height: 30)

                        Image(systemName: kuraSFSymbol(for: pocket.icon, pocketName: pocket.name))
                            .font(store.appFont(size: 14, weight: .semibold))
                            .foregroundStyle(pColor)
                            .frame(width: 30, height: 30)
                            .background(pColor.opacity(0.14), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(pocket.name)
                                .font(store.appFont(size: 14, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("\(pct)%")
                                .font(store.appFont(size: 11, weight: .regular))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 14, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(pocket.balance < 0 ? Color.red : Color.primary)

                        Image(systemName: "chevron.right")
                            .font(store.appFont(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if idx < displayedPockets.count - 1 {
                    Divider().padding(.leading, 56)
                }
            }
        }
        .kuraCardGlass(cornerRadius: 18)
    }

    // MARK: - 4. Expandable Home Drawers (Accurate Bills & Separated Debts)

    private var expandableBillsDrawer: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    billsDrawerExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.fill")
                        .font(store.appFont(size: 14, weight: .regular))
                        .foregroundStyle(.orange)
                        .frame(width: 32, height: 32)
                        .background(Color.orange.opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "บิลที่รอตัดรอบนี้" : "Upcoming Bills This Month")
                            .font(store.appFont(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(store.isThai
                             ? "ค้างจ่าย \(store.unpaidMonthlyBillsCount) รายการ"
                             : "\(store.unpaidMonthlyBillsCount) unpaid bills")
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(KuraDateHelper.formatMoney(store.unpaidMonthlyBillsTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 14, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                    Image(systemName: billsDrawerExpanded ? "chevron.up" : "chevron.down")
                        .font(store.appFont(size: 12, weight: .bold))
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
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(.green)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(store.unpaidMonthlyBills.prefix(6)) { bill in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bill.name)
                                        .font(store.appFont(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    Text(store.isThai ? "วันที่ \(bill.dueDay) · \(store.pocketName(for: bill.pocketId))" : "Day \(bill.dueDay) · \(store.pocketName(for: bill.pocketId))")
                                        .font(store.appFont(size: 11, weight: .regular))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(KuraDateHelper.formatMoney(bill.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(store.appFont(size: 12, weight: .bold))
                                    .monospacedDigit()
                                Button {
                                    payingBill = bill
                                } label: {
                                    Text(store.isThai ? "จ่าย" : "Pay")
                                        .font(store.appFont(size: 11, weight: .bold))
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
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(store.accentColor)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 6)
            }
        }
        .kuraCardGlass(cornerRadius: 18)
    }

    private var expandableDebtsDrawer: some View {
        let owedTotal = store.debtsOwedTotal
        let instTotal = store.debtsInstallmentTotal
        let recvTotal = store.debtsReceivableTotal
        let activeDebts = store.state.debts.filter { !$0.isSettled }

        return VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    debtsDrawerExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.left.arrow.right.circle.fill")
                        .font(store.appFont(size: 14, weight: .regular))
                        .foregroundStyle(owedTotal > 0 ? Color.red : Color.green)
                        .frame(width: 32, height: 32)
                        .background((owedTotal > 0 ? Color.red : Color.green).opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isThai ? "หนี้ที่เราค้าง & ผ่อนชำระ" : "Debts & Installments")
                            .font(store.appFont(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                        HStack(spacing: 6) {
                            if instTotal > 0 {
                                Text((store.isThai ? "ผ่อนชำระ " : "Installments ") + KuraDateHelper.formatMoney(instTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            }
                            if recvTotal > 0 {
                                Text((store.isThai ? "· รอรับคืน " : "· Receivable ") + KuraDateHelper.formatMoney(recvTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            }
                            if instTotal == 0 && recvTotal == 0 {
                                Text(store.isThai ? "\(activeDebts.count) รายการที่ยังเปิดอยู่" : "\(activeDebts.count) active items")
                            }
                        }
                        .font(store.appFont(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    Spacer()
                    Text(KuraDateHelper.formatMoney(owedTotal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 14, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(owedTotal > 0 ? Color.red : Color.green)
                    Image(systemName: debtsDrawerExpanded ? "chevron.up" : "chevron.down")
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if debtsDrawerExpanded {
                Divider().padding(.horizontal, 14)
                VStack(spacing: 10) {
                    // Clean 3-bucket summary pills
                    HStack(spacing: 6) {
                        debtBucketPill(
                            title: store.isThai ? "หนี้ที่เราค้าง" : "Owed",
                            amount: owedTotal,
                            color: .red
                        )
                        debtBucketPill(
                            title: store.isThai ? "ผ่อนชำระ" : "Installment",
                            amount: instTotal,
                            color: .orange
                        )
                        debtBucketPill(
                            title: store.isThai ? "คนอื่นติดเรา" : "Receivable",
                            amount: recvTotal,
                            color: .green
                        )
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 4)

                    if activeDebts.isEmpty {
                        Text(store.isThai ? "ไม่มีหนี้สินค้างชำระ" : "No active debts")
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(activeDebts.prefix(6)) { debt in
                            let badgeColor: Color = debt.isInstallment ? .orange : (debt.direction == "receivable" ? .green : .red)
                            let badgeLabel: String = debt.isInstallment
                                ? (store.isThai ? "ผ่อนชำระ" : "Installment")
                                : (debt.direction == "receivable" ? (store.isThai ? "คนอื่นติดเรา" : "Receivable") : (store.isThai ? "หนี้ที่เราค้าง" : "Owed"))
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(badgeColor)
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(debt.name)
                                        .font(store.appFont(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    Text(badgeLabel)
                                        .font(store.appFont(size: 11, weight: .regular))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(KuraDateHelper.formatMoney(debt.remaining, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(store.appFont(size: 12, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(badgeColor)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 2)
                        }
                    }

                    Button {
                        onNavigatePlan(2)
                    } label: {
                        Text(store.isThai ? "ไปที่หน้าจัดการหนี้สิน ›" : "Open Debt Manager ›")
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(store.accentColor)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 6)
            }
        }
        .kuraCardGlass(cornerRadius: 18)
    }

    private func debtBucketPill(title: String, amount: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(KuraDateHelper.formatMoney(amount, hideDecimals: true, masked: store.state.privacy))
                .font(store.appFont(size: 12, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 5. Activity Section (Native iOS 26 Segmented Picker: List | Calendar)

    private var activityHeaderAndFilters: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.isThai ? "ความเคลื่อนไหว" : "Activity")
                    .font(store.appFont(size: 17, weight: .bold))
                Spacer()
                if activityMode == 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAllTxs.toggle()
                        }
                    } label: {
                        Text(showAllTxs
                             ? (store.isThai ? "เฉพาะเดือนนี้" : "This Month")
                             : (store.isThai ? "ดูทั้งหมด" : "View All"))
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(store.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }

            KuraSegmentedPill(
                selection: $activityMode,
                items: [
                    (0, store.isThai ? "รายการ" : "List", nil),
                    (1, store.isThai ? "ปฏิทิน" : "Calendar", nil)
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
                            .font(store.appFont(size: 12, weight: .regular))
                            .foregroundStyle(.secondary)
                        TextField(store.isThai ? "ค้นหาอัจฉริยะ (เช่น ข้าว >100 -กาแฟ #แท็ก)..." : "Smart search (e.g. food >100 -coffee #tag)...", text: $searchText)
                            .font(store.appFont(size: 13.5, weight: .regular))
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(store.appFont(size: 12, weight: .regular))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .kuraCardGlass(cornerRadius: 14)

                    Menu {
                        Button(store.isThai ? "ทุกกระเป๋า" : "All Pockets") { filterPocketId = "all" }
                        ForEach(store.visiblePockets) { p in
                            Button(p.name) { filterPocketId = p.id }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                            Text(filterPocketId == "all" ? (store.isThai ? "กระเป๋า" : "Pocket") : store.pocketName(for: filterPocketId))
                                .lineLimit(1)
                        }
                        .font(store.appFont(size: 12, weight: .semibold))
                        .foregroundStyle(filterPocketId == "all" ? Color.primary : store.accentColor)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .kuraCardGlass(cornerRadius: 14)
                    }
                }

                if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedTag != nil {
                    let sInc = filteredTxs.filter { $0.type == "income" }.reduce(0.0) { $0 + $1.amount }
                    let sExp = filteredTxs.filter { $0.type == "expense" }.reduce(0.0) { $0 + $1.amount }
                    let sNet = sInc - sExp
                    HStack(spacing: 10) {
                        Text(store.isThai ? "พบ \(filteredTxs.count) รายการ" : "\(filteredTxs.count) results")
                            .font(store.appFont(size: 11.5, weight: .bold))
                            .foregroundStyle(store.accentColor)
                        Spacer()
                        if sInc > 0 {
                            Text("+" + KuraDateHelper.formatMoney(sInc, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(store.appFont(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.green)
                        }
                        if sExp > 0 {
                            Text("-" + KuraDateHelper.formatMoney(sExp, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(store.appFont(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.red)
                        }
                        Text((store.isThai ? "สุทธิ " : "Net ") + (sNet >= 0 ? "+" : "-") + KuraDateHelper.formatMoney(abs(sNet), hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 11, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .kuraCardGlass(cornerRadius: 12)
                }

                // Clean #Tag filter chips + Manage Tags button
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button {
                            showTagManager = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "tag.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text(store.isThai ? "ตั้งค่าแท็ก" : "Tags")
                                    .font(store.appFont(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(store.accentColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(store.accentColor.opacity(0.12))
                            )
                        }
                        .buttonStyle(.plain)

                        ForEach(store.allHashtags, id: \.self) { tag in
                            let active = selectedTag == tag
                            let tagColor = store.colorHex(forHashtag: tag).map { Color(hex: $0) } ?? store.accentColor
                            Button {
                                selectedTag = active ? nil : tag
                            } label: {
                                Text(tag)
                                    .font(store.appFont(size: 11, weight: .semibold))
                                    .foregroundStyle(active ? Color.white : Color.primary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule().fill(active ? tagColor : KuraPalette.card(for: scheme))
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(active ? Color.clear : tagColor.opacity(0.32), lineWidth: 0.9)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }


            }
        }
    }

    private func dailyTimelineParts(_ isoDate: String) -> (weekday: String, dayNum: String, isToday: Bool) {
        let todayISO = KuraDateHelper.todayISO()
        guard let d = KuraDateHelper.parsedDate(from: isoDate) else {
            return ("", String(isoDate.suffix(2)), isoDate == todayISO)
        }
        let isToday = (KuraDateHelper.isoString(from: d) == todayISO)
        let dayNum = KuraDateHelper.dayNumberString(from: d)
        if isToday {
            return (store.isThai ? "วันนี้" : "Today", dayNum, true)
        }
        return (KuraDateHelper.weekdayShortLabel(from: d, isThai: store.isThai), dayNum, false)
    }

    private func dailyHeaderRow(dateStr: String, txs: [KuraTransaction]) -> some View {
        let parts = dailyTimelineParts(dateStr)
        let dayExpense = txs.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
        let dayIncome = txs.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
        let transferCount = txs.filter { $0.type == "transfer" }.count
        let headerShape = UnevenRoundedRectangle(
            topLeadingRadius: 18,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 18,
            style: .continuous
        )

        return HStack(alignment: .center, spacing: 10) {
            Text(parts.dayNum)
                .font(store.appFont(size: 14, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(parts.isToday ? Color.white : Color.primary)
                .frame(width: 28, height: 28)
                .background(
                    Circle().fill(parts.isToday ? store.accentColor : Color.primary.opacity(scheme == .dark ? 0.12 : 0.08))
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(parts.weekday)
                        .font(store.appFont(size: 12, weight: .bold))
                        .foregroundStyle(parts.isToday ? store.accentColor : Color.primary)
                    Text("·")
                        .foregroundStyle(Color.secondary)
                    Text(KuraDateHelper.displayDateHeader(dateStr, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                        .font(store.appFont(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                }
                if transferCount > 0 {
                    Text(store.isThai ? "โอนย้าย \(transferCount) รายการ" : "\(transferCount) transfer(s)")
                        .font(store.appFont(size: 10.5, weight: .regular))
                        .foregroundStyle(Color.blue.opacity(0.85))
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 2) {
                if dayExpense > 0 || (dayIncome == 0 && transferCount > 0) {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(dayExpense > 0 ? Color.red.opacity(0.85) : Color.secondary)
                        Text(KuraDateHelper.formatMoney(dayExpense, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 13, weight: .bold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(dayExpense > 0 ? Color.primary : Color.secondary)
                    }
                }
                if dayIncome > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.green)
                        Text("+" + KuraDateHelper.formatMoney(dayIncome, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(store.appFont(size: 12, weight: .bold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(Color.green)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            ZStack {
                headerShape.fill(KuraPalette.card(for: scheme))
                headerShape.fill(Color.primary.opacity(scheme == .dark ? 0.05 : 0.035))
            }
        )
        .clipShape(headerShape)
        .overlay(alignment: .bottom) {
            Divider()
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

        return Button {
            editingTx = tx
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(iconColor.opacity(0.14))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: iconName)
                            .font(store.appFont(size: 12, weight: .bold))
                            .foregroundStyle(iconColor)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(tx.title)
                        .font(store.appFont(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 4) {
                        Text(pocketSubtitle)
                            .lineLimit(1)
                        if let timeStr {
                            Text("· \(timeStr)")
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .font(store.appFont(size: 11.5, weight: .regular))
                    .foregroundStyle(.secondary)

                    if let note = tx.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                        Text(note)
                            .font(store.appFont(size: 11, weight: .regular))
                            .foregroundStyle(Color.secondary.opacity(0.82))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    Text((isInc ? "+" : (isTrf ? "" : "-")) + KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                        .font(store.appFont(size: 14.5, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(isInc ? Color.green : (isTrf ? Color.blue : Color.primary))

                    KuraChevron()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                editingTx = tx
            } label: {
                Label(store.isThai ? "แก้ไขรายการ" : "Edit", systemImage: "pencil")
            }
            Button {
                let txType = KuraTxType(rawValue: tx.type) ?? .expense
                store.logTransaction(
                    title: tx.title,
                    amount: tx.amount,
                    type: txType,
                    pocketId: tx.pocketId,
                    toPocketId: tx.toPocketId,
                    date: Date(),
                    note: tx.note
                )
            } label: {
                Label(store.isThai ? "ทำซ้ำรายการวันนี้" : "Duplicate Today", systemImage: "doc.on.doc")
            }
            Divider()
            Button(role: .destructive) {
                pendingDeleteTx = tx
            } label: {
                Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
            }
                                                .tint(.red)
        }
    }
}

/// Quick Preset Manager Sheet (opened from `ปุ่มลัด` on Home or Settings).
struct QuickPresetManagerSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    @State private var editingPreset: KuraPreset? = nil
    @State private var pendingDeletePreset: KuraPreset? = nil
    @State private var showAddForm: Bool = false

    var body: some View {
        NavigationStack {
            List {
                if store.state.presets.isEmpty {
                    Text(store.isThai ? "ยังไม่มีปุ่มลัดด่วน กด + ด้านบนเพื่อสร้าง" : "No quick presets yet. Tap + to create one.")
                        .font(store.appFont(size: 14, weight: .regular))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.state.presets) { pr in
                        Button {
                            editingPreset = pr
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(pr.label)
                                        .font(store.appFont(size: 14.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    Text("\(store.pocketName(for: pr.pocketId)) · \(KuraTxType(rawValue: pr.type)?.label(isThai: store.isThai) ?? pr.type)")
                                        .font(store.appFont(size: 12, weight: .regular))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 6)
                                Text(KuraDateHelper.formatMoney(pr.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(store.appFont(size: 14.5, weight: .bold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .foregroundStyle(.primary)
                                KuraChevron()
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingDeletePreset = pr
                            } label: {
                                Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                            }
                                                .tint(.red)
                        }
                        .contextMenu {
                            Button {
                                editingPreset = pr
                            } label: {
                                Label(store.isThai ? "แก้ไข" : "Edit", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                pendingDeletePreset = pr
                            } label: {
                                Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                            }
                                                .tint(.red)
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
                    .presentationDetents([.large])
            }
            .sheet(item: $editingPreset) { pr in
                QuickPresetEditorForm(editing: pr)
                    .environmentObject(store)
                    .presentationDetents([.large])
            }
            .alert(
                store.isThai ? "ยืนยันลบปุ่มลัดนี้?" : "Delete Quick Preset?",
                isPresented: Binding(get: { pendingDeletePreset != nil }, set: { if !$0 { pendingDeletePreset = nil } })
            ) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeletePreset = nil }
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let pr = pendingDeletePreset { store.deletePreset(id: pr.id) }
                    pendingDeletePreset = nil
                }
            } message: {
                if let pr = pendingDeletePreset {
                    Text(store.isThai ? "ต้องการลบปุ่มลัด \"\(pr.label)\" ใช่หรือไม่?" : "Delete preset \"\(pr.label)\"?")
                }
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
                    ForEach(store.selectablePockets(including: pocketId)) { p in
                        Text(p.name).tag(p.id)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(KuraAmbientBackdrop())
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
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
                    amountText = editing.amount.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", editing.amount) : String(format: "%.2f", editing.amount)
                    type = KuraTxType(rawValue: editing.type) ?? .expense
                    pocketId = editing.pocketId
                } else {
                    pocketId = store.state.pockets.first?.id ?? ""
                }
            }
        }
    }
}
