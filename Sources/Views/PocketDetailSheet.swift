import SwiftUI

struct PocketDetailSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    let pocketId: String
    @State private var showEditPocket: Bool = false
    @State private var showQuickLogForPocket: Bool = false
    @State private var editingTx: KuraTransaction? = nil
    @State private var pendingDeleteTx: KuraTransaction? = nil
    @State private var showDeleteConfirm: Bool = false
    @State private var showHistoryList: Bool = true
    @State private var showAllHistory: Bool = false

    private var pocket: KuraPocket? {
        store.pocket(for: pocketId)
    }

    private var pocketTxs: [KuraTransaction] {
        store.sortedTxs.filter { $0.pocketId == pocketId || $0.toPocketId == pocketId }
    }

    var body: some View {
        NavigationStack {
            List {
                if let pocket {
                    let pColor = Color(hex: pocket.color)
                    let goalT = pocket.goalTarget ?? 0
                    let budgetL = pocket.budgetLimit ?? 0
                    let targetVal = goalT > 0 ? goalT : (budgetL > 0 ? budgetL : 0)
                    let ratio = targetVal > 0 ? min(1.0, max(0.0, pocket.balance / targetVal)) : nil

                    VStack(alignment: .leading, spacing: 14) {
                        // Pocket Header Card (Liquid Glass)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                Image(systemName: kuraSFSymbol(for: pocket.icon, pocketName: pocket.name))
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(pColor)
                                    .frame(width: 46, height: 46)
                                    .background(pColor.opacity(0.18), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pocket.name)
                                        .font(store.appFont(size: 19, weight: .bold))
                                    Text(roleLabel(pocket))
                                        .font(store.appFont(size: 12, weight: .regular))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    store.togglePocketHidden(id: pocket.id)
                                } label: {
                                    Image(systemName: (pocket.hidden ?? false) ? "eye.slash.fill" : "eye.fill")
                                        .font(store.appFont(size: 14, weight: .regular))
                                        .foregroundStyle((pocket.hidden ?? false) ? store.accentColor : Color.secondary)
                                        .frame(width: 34, height: 34)
                                        .kuraLiquidCircle(interactive: true)
                                }
                                .buttonStyle(.plain)
                            }

                            Text(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(pocket.balance < 0 ? .red : .primary)

                            if let ratio {
                                VStack(alignment: .leading, spacing: 4) {
                                    ProgressView(value: ratio)
                                        .tint(pColor)
                                    HStack {
                                        Text((goalT > 0 ? (store.isThai ? "เป้าหมาย " : "Target ") : (store.isThai ? "งบ " : "Limit ")) + KuraDateHelper.formatMoney(targetVal, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                            .font(store.appFont(size: 12, weight: .regular))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Text("\(Int(ratio * 100))%")
                                            .font(store.appFont(size: 12, weight: .semibold))
                                            .foregroundStyle(pColor)
                                    }
                                }
                            }
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .kuraCardGlass(cornerRadius: 24, tint: pColor.opacity(0.12), borderColor: pColor.opacity(0.45))

                        // Kura v4 Pocket Action Menu Grid
                        VStack(spacing: 10) {
                            HStack(spacing: 10) {
                                Button {
                                    showQuickLogForPocket = true
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "plus.circle.fill")
                                        Text(store.isThai ? "บันทึกรายการด่วน" : "Quick Log")
                                            .lineLimit(1)
                                    }
                                    .font(store.appFont(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .kuraLiquidCapsule(tint: pColor, interactive: true)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    showEditPocket = true
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "slider.horizontal.3")
                                        Text(store.isThai ? "แก้ไขกระเป๋า" : "Edit Pocket")
                                            .lineLimit(1)
                                    }
                                    .font(store.appFont(size: 14, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .kuraLiquidCapsule(interactive: true)
                                }
                                .buttonStyle(.plain)
                            }

                            HStack(spacing: 10) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showHistoryList.toggle()
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "clock.arrow.circlepath")
                                        Text(store.isThai ? "ดูประวัติ (\(pocketTxs.count))" : "History (\(pocketTxs.count))")
                                            .lineLimit(1)
                                    }
                                    .font(store.appFont(size: 12, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .kuraLiquidCapsule(interactive: true)
                                }
                                .buttonStyle(.plain)

                                Button(role: .destructive) {
                                    showDeleteConfirm = true
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "trash")
                                        Text(store.isThai ? "ลบกระเป๋า" : "Delete")
                                            .lineLimit(1)
                                    }
                                    .font(store.appFont(size: 12, weight: .semibold))
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .kuraLiquidCapsule(tint: Color.red.opacity(0.12), interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                    }
                    .kuraPlainListRow(insets: EdgeInsets(top: 12, leading: 16, bottom: 14, trailing: 16))

                    if showHistoryList {
                        HStack {
                            Text(store.isThai ? "ประวัติรายการในกระเป๋านี้" : "Pocket History")
                                .font(store.appFont(size: 17, weight: .bold))
                            Spacer()
                            Text("\(pocketTxs.count)")
                                .font(store.appFont(size: 12, weight: .regular))
                                .foregroundStyle(.secondary)
                        }
                        .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))

                        if pocketTxs.isEmpty {
                            Text(store.isThai ? "ยังไม่มีรายการในกระเป๋านี้" : "No transactions in this pocket yet")
                                .font(store.appFont(size: 14, weight: .regular))
                                .foregroundStyle(.secondary)
                                .padding(20)
                                .frame(maxWidth: .infinity)
                                .kuraCardGlass(cornerRadius: 20)
                                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 16, trailing: 16))
                        } else {
                            let displayedTxs = showAllHistory ? pocketTxs : Array(pocketTxs.prefix(40))
                            let hasShowAll = (!showAllHistory && pocketTxs.count > 40)
                            ForEach(Array(displayedTxs.enumerated()), id: \.element.id) { idx, tx in
                                let isFirst = (idx == 0)
                                let isLast = (idx == displayedTxs.count - 1 && !hasShowAll)
                                Button {
                                    editingTx = tx
                                } label: {
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(tx.type == "income" ? Color.green.opacity(0.18) : (tx.type == "transfer" ? Color.blue.opacity(0.18) : Color.red.opacity(0.16)))
                                            .frame(width: 36, height: 36)
                                            .overlay(
                                                Image(systemName: tx.type == "income" ? "arrow.down.left" : (tx.type == "transfer" ? "arrow.left.arrow.right" : "arrow.up.right"))
                                                    .font(store.appFont(size: 12, weight: .bold))
                                                    .foregroundStyle(tx.type == "income" ? .green : (tx.type == "transfer" ? .blue : .red))
                                            )
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(tx.title)
                                                .font(store.appFont(size: 14.5, weight: .medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                            Text(KuraDateHelper.displayDateHeader(tx.date, isThai: store.isThai, useBuddhistEra: store.useBuddhistEra))
                                                .font(store.appFont(size: 11.5, weight: .regular))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                            if let note = tx.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                                                Text(note)
                                                    .font(store.appFont(size: 11, weight: .regular))
                                                    .foregroundStyle(Color.secondary.opacity(0.82))
                                                    .lineLimit(1)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                        let txPrefix: String = {
                                            if tx.type == "income" { return "+" }
                                            if tx.type == "expense" { return "-" }
                                            if tx.toPocketId == pocketId { return "+" }
                                            if let signed = tx.signedAmount, tx.toPocketId == nil { return signed >= 0 ? "+" : "-" }
                                            return "-"
                                        }()
                                        HStack(spacing: 8) {
                                            Text(txPrefix + KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                                .font(store.appFont(size: 14.5, weight: .semibold))
                                                .monospacedDigit()
                                                .contentTransition(.numericText())
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                                .foregroundStyle(tx.type == "income" ? .green : (tx.type == "transfer" ? .blue : .primary))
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
                                    Button(role: .destructive) {
                                        pendingDeleteTx = tx
                                    } label: {
                                        Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                                    }
                                                .tint(.red)
                                }
                                .kuraGroupedCardRow(isFirst: isFirst, isLast: isLast, cornerRadius: 20, scheme: scheme)
                                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: isLast ? 20 : 0, trailing: 16))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        pendingDeleteTx = tx
                                    } label: {
                                        Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                                    }
                                                .tint(.red)
                                }
                            }

                            if hasShowAll {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) { showAllHistory = true }
                                } label: {
                                    Text(store.isThai ? "ดูทั้งหมด (\(pocketTxs.count) รายการ)" : "Show All (\(pocketTxs.count))")
                                        .font(store.appFont(size: 13, weight: .semibold))
                                        .foregroundStyle(store.accentColor)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                }
                                .buttonStyle(.plain)
                                .kuraGroupedCardRow(isFirst: false, isLast: true, cornerRadius: 20, scheme: scheme)
                                .kuraPlainListRow(insets: EdgeInsets(top: 0, leading: 16, bottom: 20, trailing: 16))
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .background(KuraAmbientBackdrop())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(pocket?.name ?? (store.isThai ? "กระเป๋าเงิน" : "Pocket"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Label(store.isThai ? "กลับ" : "Back", systemImage: "chevron.left")
                    }
                }
            }
            .alert(store.isThai ? "ยืนยันลบกระเป๋า?" : "Delete this pocket?", isPresented: $showDeleteConfirm) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let pocket {
                        store.deletePocket(id: pocket.id)
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showEditPocket) {
                if let pocket {
                    PocketEditorSheet(editing: pocket)
                        .environmentObject(store)
                }
            }
            .sheet(isPresented: $showQuickLogForPocket) {
                QuickLogSheet(initialPocketId: pocketId)
                    .environmentObject(store)
            }
            .alert(
                store.isThai ? "ยืนยันลบรายการนี้?" : "Delete Transaction?",
                isPresented: Binding(get: { pendingDeleteTx != nil }, set: { if !$0 { pendingDeleteTx = nil } })
            ) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeleteTx = nil }
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let tx = pendingDeleteTx { store.deleteTransaction(id: tx.id) }
                    pendingDeleteTx = nil
                }
            } message: {
                if let tx = pendingDeleteTx {
                    Text(store.isThai ? "ต้องการลบ \"\(tx.title)\" ใช่หรือไม่?" : "Delete \"\(tx.title)\"?")
                }
            }
            .sheet(item: $editingTx) { tx in
                QuickLogSheet(editing: tx)
                    .environmentObject(store)
            }
        }
    }

    private func roleLabel(_ p: KuraPocket) -> String {
        if (p.goalTarget ?? 0) > 0 || p.role == "goal" {
            return store.isThai ? "กระเป๋าเป้าหมายออม" : "Savings Goal Pocket"
        }
        if (p.budgetLimit ?? 0) > 0 || p.role == "budget" {
            return store.isThai ? "กระเป๋างบคุมรายจ่าย" : "Budget Pocket"
        }
        return store.isThai ? "กระเป๋าทั่วไป" : "General Pocket"
    }
}

struct PocketEditorSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraPocket? = nil
    var defaultRole: String = "general"

    @State private var name: String = ""
    @State private var balanceText: String = "0"
    @State private var colorHex: String = "#EA580C"
    @State private var iconKey: String = "wallet"
    @State private var role: String = "general"
    @State private var targetText: String = ""
    @State private var showDeleteConfirm: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section(store.isThai ? "ข้อมูลกระเป๋า" : "Pocket Info") {
                    TextField(store.isThai ? "ชื่อกระเป๋า (เช่น ค่าอาหาร, เงินเก็บ)" : "Pocket name", text: $name)
                    TextField(store.isThai ? "ยอดคงเหลือ" : "Balance", text: $balanceText)
                        .keyboardType(.decimalPad)
                    Picker(store.isThai ? "ประเภทกระเป๋า" : "Role", selection: $role) {
                        Text(store.isThai ? "ทั่วไป" : "General").tag("general")
                        Text(store.isThai ? "เป้าหมายออม" : "Goal").tag("goal")
                        Text(store.isThai ? "งบรายจ่าย" : "Budget").tag("budget")
                    }
                    .pickerStyle(.segmented)

                    if role == "goal" || role == "budget" {
                        TextField(
                            role == "goal"
                                ? (store.isThai ? "ยอดเป้าหมาย" : "Goal target")
                                : (store.isThai ? "วงเงินงบประมาณ" : "Budget limit"),
                            text: $targetText
                        )
                        .keyboardType(.decimalPad)
                    }
                }

                Section(store.isThai ? "สีประจำกระเป๋า" : "Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(KuraPalette.colorSwatches, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 30, height: 30)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: colorHex.uppercased() == hex.uppercased() ? 3 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section(store.isThai ? "ไอคอน" : "Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(KuraPalette.iconChoices, id: \.key) { choice in
                            Button {
                                iconKey = choice.key
                            } label: {
                                Image(systemName: choice.symbol)
                                    .font(store.appFont(size: 15, weight: .regular))
                                    .foregroundStyle(iconKey == choice.key ? Color.white : Color(hex: colorHex))
                                    .frame(width: 36, height: 36)
                                    .background(
                                        Circle().fill(iconKey == choice.key ? Color(hex: colorHex) : Color(hex: colorHex).opacity(0.15))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if editing != nil {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label(store.isThai ? "ลบกระเป๋านี้" : "Delete Pocket", systemImage: "trash")
                        }
                                                .tint(.red)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editing == nil ? (store.isThai ? "เพิ่มกระเป๋าใหม่" : "New Pocket") : (store.isThai ? "แก้ไขกระเป๋า" : "Edit Pocket"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let targetVal = Double(targetText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let gTarget = role == "goal" ? targetVal : 0
                        let bLimit = role == "budget" ? targetVal : 0
                        let bal = Double(balanceText.replacingOccurrences(of: ",", with: ""))
                        if let editing {
                            store.updatePocket(
                                id: editing.id,
                                name: name,
                                balance: bal,
                                color: colorHex,
                                icon: iconKey,
                                role: role,
                                goalTarget: gTarget,
                                budgetLimit: bLimit
                            )
                        } else {
                            store.addPocket(
                                name: name,
                                balance: bal ?? 0,
                                color: colorHex,
                                icon: iconKey,
                                role: role,
                                goalTarget: gTarget,
                                budgetLimit: bLimit
                            )
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert(store.isThai ? "ยืนยันลบกระเป๋า?" : "Delete this pocket?", isPresented: $showDeleteConfirm) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let editing {
                        store.deletePocket(id: editing.id)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let editing {
                    name = editing.name
                    balanceText = String(format: "%.2f", editing.balance)
                    colorHex = editing.color
                    iconKey = editing.icon ?? "wallet"
                    if (editing.goalTarget ?? 0) > 0 || editing.role == "goal" {
                        role = "goal"
                        targetText = (editing.goalTarget ?? 0) > 0 ? String(format: "%.0f", editing.goalTarget ?? 0) : ""
                    } else if (editing.budgetLimit ?? 0) > 0 || editing.role == "budget" {
                        role = "budget"
                        targetText = (editing.budgetLimit ?? 0) > 0 ? String(format: "%.0f", editing.budgetLimit ?? 0) : ""
                    } else {
                        role = "general"
                    }
                } else {
                    role = defaultRole
                }
            }
        }
    }
}
