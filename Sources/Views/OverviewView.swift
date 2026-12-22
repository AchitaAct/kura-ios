import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    let onOpenQuickLog: (KuraTxType) -> Void
    let onOpenSplitIncome: () -> Void

    @Namespace private var glassMorphNS
    @State private var isFabExpanded: Bool = false
    @State private var activityMode: Int = 0 // 0 = list, 1 = calendar
    @State private var searchText: String = ""
    @State private var selectedPocket: KuraPocket? = nil
    @State private var showAddPocket: Bool = false
    @State private var editingTx: KuraTransaction? = nil

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var filteredTxs: [KuraTransaction] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = store.sortedTxs
        if q.isEmpty { return Array(base.prefix(25)) }
        return base.filter { tx in
            tx.title.lowercased().contains(q)
                || (tx.note?.lowercased().contains(q) ?? false)
                || store.pocketName(for: tx.pocketId).lowercased().contains(q)
                || tx.date.contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        heroBalanceCard
                        safeToSpendCard
                        quickPresetsRow
                        pocketsSection
                        activitySection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 96)
                }
                .background(KuraAmbientBackdrop())
                .refreshable {
                    await store.pullFromGoogleSheet()
                }

                // Dimming tap-out layer when Liquid Glass FAB is expanded
                if isFabExpanded {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                                isFabExpanded = false
                            }
                        }
                }

                morphingActionFab
                    .padding(.trailing, 16)
                    .padding(.bottom, 14)
            }
            .navigationTitle("Kura")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if store.hasCloudSync {
                        Button {
                            Task { await store.pullFromGoogleSheet() }
                        } label: {
                            Image(systemName: store.isSyncing ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.clockwise")
                        }
                    }
                    Button {
                        store.togglePrivacy()
                    } label: {
                        Image(systemName: store.state.privacy ? "eye.slash" : "eye")
                    }
                    Button {
                        onOpenQuickLog(.expense)
                    } label: {
                        Label(store.isThai ? "บันทึก" : "Log", systemImage: "plus")
                            .fontWeight(.semibold)
                    }
                    .tint(KuraPalette.accent)
                }
            }
            .sheet(item: $selectedPocket) { pk in
                PocketDetailSheet(pocketId: pk.id)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showAddPocket) {
                PocketEditorSheet()
                    .environmentObject(store)
            }
            .sheet(item: $editingTx) { tx in
                QuickLogSheet(editing: tx)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    // MARK: - iOS 26 Liquid Glass Morphing Action Button

    @ViewBuilder
    private var morphingActionFab: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                fabStackContent
            }
        } else {
            fabStackContent
        }
    }

    private var fabStackContent: some View {
        VStack(alignment: .trailing, spacing: 10) {
            if isFabExpanded {
                fabActionChip(
                    id: "fab_split",
                    title: store.isThai ? "แบ่งรายรับ" : "Split Income",
                    icon: "arrow.triangle.branch",
                    tint: .purple
                ) {
                    onOpenSplitIncome()
                }
                fabActionChip(
                    id: "fab_transfer",
                    title: store.isThai ? "โอนย้าย" : "Transfer",
                    icon: "arrow.left.arrow.right",
                    tint: .blue
                ) {
                    onOpenQuickLog(.transfer)
                }
                fabActionChip(
                    id: "fab_income",
                    title: store.isThai ? "รายรับ" : "Income",
                    icon: "arrow.down.left",
                    tint: .green
                ) {
                    onOpenQuickLog(.income)
                }
                fabActionChip(
                    id: "fab_expense",
                    title: store.isThai ? "รายจ่าย / สแกนสลิป" : "Expense / Scan Slip",
                    icon: "doc.viewfinder.fill",
                    tint: KuraPalette.accent
                ) {
                    onOpenQuickLog(.expense)
                }
            }

            Button {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                    isFabExpanded.toggle()
                }
            } label: {
                Image(systemName: isFabExpanded ? "xmark" : "plus")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .kuraLiquidCircle(tint: KuraPalette.accent, interactive: true)
                    .kuraGlassID("fab_main", in: glassMorphNS)
            }
            .buttonStyle(.plain)
            .shadow(color: KuraPalette.accent.opacity(0.32), radius: 12, y: 6)
        }
    }

    private func fabActionChip(id: String, title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                isFabExpanded = false
            }
            action()
        } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(tint, in: Circle())
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .kuraLiquidCapsule(tint: tint.opacity(0.14), interactive: true)
            .kuraGlassID(id, in: glassMorphNS)
        }
        .buttonStyle(.plain)
        .transition(.scale(scale: 0.75, anchor: .bottomTrailing).combined(with: .opacity))
    }

    // MARK: - Hero Balance & Safe-to-Spend

    private var heroBalanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                KuraToriiMark(size: 18, color: KuraPalette.toriiRed)
                Text("蔵 · " + (store.isThai ? "ยอดรวมทุกกระเป๋า" : "Total Balance"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 6) {
                    Text("\(store.visiblePockets.count) " + (store.isThai ? "กระเป๋า" : "pockets"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    if store.hasCloudSync {
                        Label(store.isSyncing ? (store.isThai ? "ซิงก์" : "Sync") : "Sheet", systemImage: "checkmark.icloud.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .kuraLiquidCapsule(interactive: false)
                    }
                }
            }
            Text(KuraDateHelper.formatMoney(store.totalBalance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            HStack(spacing: 10) {
                Button {
                    onOpenQuickLog(.expense)
                } label: {
                    Label(store.isThai ? "บันทึกรายการ" : "Quick Log", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .kuraLiquidCapsule(tint: KuraPalette.accent, interactive: true)
                }
                .buttonStyle(.plain)

                Button {
                    onOpenSplitIncome()
                } label: {
                    Label(store.isThai ? "แบ่งรายรับ" : "Split", systemImage: "arrow.triangle.branch")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .kuraLiquidCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
        .padding(20)
        .background(
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(KuraPalette.card(for: scheme))
                Circle()
                    .fill(KuraPalette.moonGold.opacity(scheme == .dark ? 0.14 : 0.09))
                    .frame(width: 140, height: 140)
                    .blur(radius: 26)
                    .offset(x: 34, y: -38)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.22 : 0.65),
                            KuraPalette.accent.opacity(scheme == .dark ? 0.20 : 0.14),
                            Color.primary.opacity(scheme == .dark ? 0.08 : 0.05)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }

    private var safeToSpendCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.caption)
                        .foregroundStyle(.mint)
                    Text(store.isThai ? "ใช้ได้อย่างปลอดภัย / วัน" : "Safe-to-Spend / Day")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(KuraDateHelper.formatMoney(store.safeToSpendDaily, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.mint)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text((store.isThai ? "รายสัปดาห์ " : "Weekly ") + KuraDateHelper.formatMoney(store.safeToSpendWeekly, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                Text(store.isThai
                     ? "เหลือ \(store.daysRemainingInMonth) วัน · หักบิลค้างแล้ว"
                     : "\(store.daysRemainingInMonth)d left · after unpaid bills")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .kuraLiquidGlass(cornerRadius: 20, tint: Color.mint.opacity(0.08), interactive: false)
    }

    @ViewBuilder
    private var quickPresetsRow: some View {
        if !store.state.presets.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.state.presets) { pr in
                        Button {
                            let txType = KuraTxType(rawValue: pr.type) ?? .expense
                            store.logTransaction(title: pr.label, amount: pr.amount, type: txType, pocketId: pr.pocketId)
                        } label: {
                            Text(pr.label)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .kuraLiquidCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Pockets Grid

    private var pocketsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.isThai ? "กระเป๋าเงิน" : "Pockets")
                    .font(.headline)
                Spacer()
                Button {
                    showAddPocket = true
                } label: {
                    Label(store.isThai ? "เพิ่มกระเป๋า" : "New Pocket", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(KuraPalette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .kuraLiquidCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            }

            if store.visiblePockets.isEmpty {
                VStack(spacing: 8) {
                    Text(store.isThai ? "ยังไม่มีกระเป๋าเงิน — ซิงก์ Google Sheet ในหน้าตั้งค่า หรือกด + เพิ่มกระเป๋า" : "No pockets yet — pull from Google Sheet in Settings or tap + New Pocket")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(store.visiblePockets) { pocket in
                        let pColor = Color(hex: pocket.color)
                        let goalT = pocket.goalTarget ?? 0
                        let budgetL = pocket.budgetLimit ?? 0
                        let targetVal = goalT > 0 ? goalT : (budgetL > 0 ? budgetL : 0)
                        let ratio = targetVal > 0 ? min(1.0, max(0.0, pocket.balance / targetVal)) : nil

                        Button {
                            selectedPocket = pocket
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Image(systemName: kuraSFSymbol(for: pocket.icon, pocketName: pocket.name))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(pColor)
                                        .frame(width: 30, height: 30)
                                        .background(pColor.opacity(0.18), in: Circle())
                                    Spacer()
                                    if goalT > 0 || pocket.role == "goal" {
                                        Text(store.isThai ? "เป้า" : "Goal")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(pColor)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(pColor.opacity(0.16), in: Capsule())
                                    } else if budgetL > 0 || pocket.role == "budget" {
                                        Text(store.isThai ? "งบ" : "Budget")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(pColor)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(pColor.opacity(0.16), in: Capsule())
                                    } else {
                                        Circle()
                                            .fill(pColor)
                                            .frame(width: 8, height: 8)
                                    }
                                }
                                Text(pocket.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(.title3.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(pocket.balance < 0 ? .red : .primary)

                                if let ratio {
                                    ProgressView(value: ratio)
                                        .tint(pColor)
                                        .scaleEffect(y: 0.72)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .kuraLiquidGlass(cornerRadius: 22, tint: pColor.opacity(0.10), interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Activity (List + Search OR Calendar)

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("", selection: $activityMode) {
                    Text(store.isThai ? "รายการล่าสุด" : "Recent").tag(0)
                    Text(store.isThai ? "ปฏิทิน" : "Calendar").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 220)

                Spacer()
                if !store.state.txs.isEmpty {
                    Text("\(store.state.txs.count) " + (store.isThai ? "รายการ" : "items"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if activityMode == 1 {
                CalendarOverviewSection { tx in
                    editingTx = tx
                }
            } else {
                // Search bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(store.isThai ? "ค้นหาชื่อรายการ กระเป๋า หรือวันที่..." : "Search transactions...", text: $searchText)
                        .font(.subheadline)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KuraPalette.card(for: scheme)))

                if filteredTxs.isEmpty {
                    Text(store.isThai ? "ไม่พบรายการ" : "No transactions found")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(KuraPalette.card(for: scheme)))
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(filteredTxs.enumerated()), id: \.element.id) { index, tx in
                            Button {
                                editingTx = tx
                            } label: {
                                HStack(spacing: 12) {
                                    Circle()
                                        .fill(tx.type == "income" ? Color.green.opacity(0.18) : (tx.type == "transfer" ? Color.blue.opacity(0.18) : Color.red.opacity(0.16)))
                                        .frame(width: 36, height: 36)
                                        .overlay(
                                            Image(systemName: tx.type == "income" ? "arrow.down.left" : (tx.type == "transfer" ? "arrow.left.arrow.right" : "arrow.up.right"))
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(tx.type == "income" ? .green : (tx.type == "transfer" ? .blue : .red))
                                        )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tx.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("\(tx.date) · \(store.pocketName(for: tx.pocketId))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text((tx.type == "income" ? "+" : (tx.type == "expense" ? "-" : "")) + KuraDateHelper.formatMoney(tx.amount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(tx.type == "income" ? .green : (tx.type == "transfer" ? .blue : .primary))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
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
                                    store.deleteTransaction(id: tx.id)
                                } label: {
                                    Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                                }
                            }
                            if index < filteredTxs.count - 1 {
                                Divider().padding(.leading, 62)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(KuraPalette.card(for: scheme))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.14 : 0.08), lineWidth: 1)
                    )
                }
            }
        }
    }
}
