import SwiftUI

struct GoalsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    private var goalPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.goalTarget ?? 0) > 0 || $0.role == "goal" }
    }

    private var budgetPockets: [KuraPocket] {
        store.state.pockets.filter { ($0.budgetLimit ?? 0) > 0 || $0.role == "budget" }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sectionBlock(
                        title: store.isThai ? "เป้าหมายออมเงิน" : "Savings Goals",
                        pockets: goalPockets,
                        isGoal: true
                    )
                    sectionBlock(
                        title: store.isThai ? "งบคุมรายจ่าย" : "Budgets",
                        pockets: budgetPockets,
                        isGoal: false
                    )
                }
                .padding(16)
            }
            .background(KuraPalette.canvas(for: scheme).ignoresSafeArea())
            .navigationTitle(store.isThai ? "เป้าหมายและงบ" : "Goals & Budgets")
        }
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
