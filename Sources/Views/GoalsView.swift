import SwiftUI

struct GoalsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme
    @State private var filter: String = "all"

    private var goalPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.goalTarget ?? 0) > 0 || $0.role == "goal" }
    }

    private var budgetPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.budgetLimit ?? 0) > 0 || $0.role == "budget" }
    }

    private var totalSaved: Double { goalPockets.reduce(0) { $0 + $1.balance } }
    private var totalRemainingBudget: Double { budgetPockets.reduce(0) { $0 + $1.balance } }
    private var totalBudgetLimit: Double { budgetPockets.reduce(0) { $0 + ($1.budgetLimit ?? 0) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip(id: "all", label: (store.isThai ? "ทั้งหมด " : "All ") + "(\(goalPockets.count + budgetPockets.count))")
                            filterChip(id: "goal", label: (store.isThai ? "เป้าหมายออม " : "Goals ") + "(\(goalPockets.count))")
                            filterChip(id: "budget", label: (store.isThai ? "งบคงเหลือ " : "Budgets ") + "(\(budgetPockets.count))")
                        }
                        .padding(.vertical, 2)
                    }

                    HStack(spacing: 12) {
                        miniStat(title: store.isThai ? "ออมรวม" : "Saved", value: totalSaved, color: .green)
                        miniStat(title: store.isThai ? "งบคงเหลือ" : "Left", value: totalRemainingBudget, color: .orange)
                    }

                    if filter == "all" || filter == "goal" {
                        sectionBlock(
                            title: store.isThai ? "เป้าหมายออมเงิน" : "Savings Goals",
                            pockets: goalPockets,
                            isGoal: true
                        )
                    }
                    if filter == "all" || filter == "budget" {
                        sectionBlock(
                            title: store.isThai ? "งบคุมรายจ่าย" : "Budgets",
                            pockets: budgetPockets,
                            isGoal: false
                        )
                    }
                }
                .padding(16)
            }
            .background(KuraPalette.canvas(for: scheme).ignoresSafeArea())
            .navigationTitle(store.isThai ? "เป้าหมายและงบ" : "Goals & Budgets")
        }
    }

    private func filterChip(id: String, label: String) -> some View {
        let active = filter == id
        return Button {
            withAnimation(.snappy) { filter = id }
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(active ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .kuraLiquidCapsule(tint: active ? KuraPalette.accent : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func miniStat(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(value, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kuraLiquidGlass(cornerRadius: 18, tint: color.opacity(0.08), interactive: false)
    }

    @ViewBuilder
    private func sectionBlock(title: String, pockets: [KuraPocket], isGoal: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            if pockets.isEmpty {
                Text(store.isThai ? "ซิงก์ Google Sheet เพื่อดึงเป้าหมายและงบของคุณ" : "Sync Google Sheet to load your goals & budgets")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
            } else {
                ForEach(pockets) { pk in
                    let target = max(1, isGoal ? (pk.goalTarget ?? 1) : (pk.budgetLimit ?? 1))
                    let ratio = min(1.0, max(0.0, pk.balance / target))
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(pk.name).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(KuraDateHelper.formatMoney(pk.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                        }
                        ProgressView(value: ratio)
                            .tint(Color(hex: pk.color))
                        HStack {
                            Text((isGoal ? (store.isThai ? "เป้าหมาย " : "Target ") : (store.isThai ? "งบ " : "Limit ")) + KuraDateHelper.formatMoney(target, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(ratio * 100))%")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
                }
            }
        }
    }
}
