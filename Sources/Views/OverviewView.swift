import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme
    let onOpenQuickLog: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    heroBalanceCard
                    quickPresetsRow
                    pocketsSection
                    recentTransactionsSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(KuraPalette.canvas(for: scheme).ignoresSafeArea())
            .refreshable {
                await store.pullFromGoogleSheet()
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
                        onOpenQuickLog()
                    } label: {
                        Label(store.isThai ? "บันทึก" : "Log", systemImage: "plus")
                            .fontWeight(.semibold)
                    }
                    .tint(KuraPalette.accent)
                }
            }
        }
    }

    private var heroBalanceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.isThai ? "ยอดรวมทุกกระเป๋า" : "Total Balance")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                if store.hasCloudSync {
                    Label(store.isSyncing ? (store.isThai ? "กำลังซิงก์" : "Syncing") : "Sheet", systemImage: "checkmark.icloud.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .kuraLiquidCapsule(interactive: false)
                }
            }
            Text(KuraDateHelper.formatMoney(store.totalBalance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())

            HStack(spacing: 12) {
                Button {
                    onOpenQuickLog()
                } label: {
                    Label(store.isThai ? "+ บันทึกรายการ" : "+ Quick Log", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .kuraLiquidCapsule(tint: KuraPalette.accent, interactive: true)
                }
                Spacer()
                Text("\(store.state.pockets.count) " + (store.isThai ? "กระเป๋า" : "pockets"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(KuraPalette.card(for: scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.14 : 0.08), lineWidth: 1)
        )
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

    private var pocketsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.isThai ? "กระเป๋าเงิน" : "Pockets")
                .font(.headline)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(store.state.pockets.filter { !($0.hidden ?? false) }) { pocket in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: kuraSFSymbol(for: pocket.icon))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color(hex: pocket.color))
                                .frame(width: 30, height: 30)
                                .background(Color(hex: pocket.color).opacity(0.18), in: Circle())
                            Spacer()
                            Circle()
                                .fill(Color(hex: pocket.color))
                                .frame(width: 8, height: 8)
                        }
                        Text(pocket.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(KuraDateHelper.formatMoney(pocket.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(pocket.balance < 0 ? .red : .primary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kuraLiquidGlass(cornerRadius: 22, tint: Color(hex: pocket.color).opacity(0.10), interactive: true)
                }
            }
        }
    }

    private var recentTransactionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.isThai ? "รายการล่าสุด" : "Recent Activity")
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(store.state.txs.prefix(15).enumerated()), id: \.element.id) { index, tx in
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
                                .lineLimit(1)
                            Text("\(tx.date) · \(pocketName(tx.pocketId))")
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
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteTransaction(id: tx.id)
                        } label: {
                            Label(store.isThai ? "ลบรายการ" : "Delete", systemImage: "trash")
                        }
                    }
                    if index < min(15, store.state.txs.count) - 1 {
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

    private func pocketName(_ id: String) -> String {
        store.state.pockets.first(where: { $0.id == id })?.name ?? "-"
    }
}
