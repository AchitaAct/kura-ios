import SwiftUI
import Charts

struct StatsView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    private var totalIncome: Double {
        store.state.txs.filter { $0.type == "income" }.reduce(0) { $0 + $1.amount }
    }

    private var totalExpense: Double {
        store.state.txs.filter { $0.type == "expense" }.reduce(0) { $0 + $1.amount }
    }

    private var pocketExpenses: [(name: String, total: Double, color: Color)] {
        let grouped = Dictionary(grouping: store.state.txs.filter { $0.type == "expense" }, by: \.pocketId)
        return grouped.compactMap { pid, items in
            let sum = items.reduce(0) { $0 + $1.amount }
            guard sum > 0 else { return nil }
            let pk = store.state.pockets.first(where: { $0.id == pid })
            return (pk?.name ?? "อื่นๆ", sum, Color(hex: pk?.color ?? "#EA580C"))
        }.sorted { $0.total > $1.total }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        statCard(title: store.isThai ? "รายรับรวม" : "Income", value: totalIncome, color: .green)
                        statCard(title: store.isThai ? "รายจ่ายรวม" : "Expense", value: totalExpense, color: .red)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text(store.isThai ? "สัดส่วนรายจ่ายตามกระเป๋า" : "Spending by Pocket")
                            .font(.headline)
                        if pocketExpenses.isEmpty {
                            Text(store.isThai ? "ยังไม่มีข้อมูลรายจ่าย" : "No expense data yet")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 160)
                        } else {
                            Chart(pocketExpenses, id: \.name) { item in
                                SectorMark(
                                    angle: .value("Amount", item.total),
                                    innerRadius: .ratio(0.58),
                                    angularInset: 2
                                )
                                .foregroundStyle(item.color)
                                .cornerRadius(6)
                            }
                            .frame(height: 210)

                            ForEach(pocketExpenses, id: \.name) { item in
                                HStack {
                                    Circle().fill(item.color).frame(width: 10, height: 10)
                                    Text(item.name).font(.subheadline)
                                    Spacer()
                                    Text(KuraDateHelper.formatMoney(item.total, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(KuraPalette.card(for: scheme)))
                }
                .padding(16)
            }
            .background(KuraPalette.canvas(for: scheme).ignoresSafeArea())
            .navigationTitle(store.isThai ? "สถิติ" : "Stats")
        }
    }

    private func statCard(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(KuraDateHelper.formatMoney(value, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(KuraPalette.card(for: scheme)))
    }
}
