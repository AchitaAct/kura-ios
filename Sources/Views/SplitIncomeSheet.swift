import SwiftUI

struct SplitIncomeSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var amountText: String = ""
    @State private var sourceTitle: String = ""
    @State private var date: Date = Date()
    @State private var pendingDeleteRuleId: String? = nil
    @State private var newPocketId: String = ""
    @State private var newMode: String = "percent"
    @State private var newValueText: String = ""
    @State private var showAddRule: Bool = false

    private var totalAmount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
    }

    private var previewAllocations: [(rule: KuraSplitRule, allocated: Double)] {
        var rem = totalAmount
        var result: [(KuraSplitRule, Double)] = []
        for rule in store.state.splitRules where rule.mode == "fixed" {
            let amt = min(rem, max(0, rule.value))
            rem -= amt
            result.append((rule, amt))
        }
        for rule in store.state.splitRules where rule.mode != "fixed" {
            let raw = totalAmount * rule.value / 100.0
            let amt = min(rem, max(0, (raw * 100).rounded() / 100))
            rem -= amt
            result.append((rule, amt))
        }
        return result
    }

    private var allocatedSum: Double {
        previewAllocations.reduce(0) { $0 + $1.allocated }
    }

    private var unallocatedAmount: Double {
        max(0, totalAmount - allocatedSum)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(store.isThai ? "ยอดรายรับที่จะแบ่ง" : "Income to Split") {
                    TextField(store.isThai ? "จำนวนเงิน (เช่น 15000)" : "Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(store.appFont(size: 22, weight: .bold))
                    TextField(store.isThai ? "ที่มา (เช่น เงินเดือน, ค่าขนม)" : "Source title", text: $sourceTitle)
                    DatePicker(store.isThai ? "วันที่" : "Date", selection: $date, displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: store.isThai ? "th_TH" : "en_US"))
                        .environment(\.calendar, Calendar(identifier: (store.isThai && store.useBuddhistEra) ? .buddhist : .gregorian))
                }

                Section {
                    if store.state.splitRules.isEmpty {
                        Text(store.isThai ? "ยังไม่มีสูตรแบ่งเงิน กดปุ่มด้านล่างเพื่อเพิ่ม" : "No split rules yet. Add one below.")
                            .font(store.appFont(size: 14, weight: .regular))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(previewAllocations, id: \.rule.id) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.pocketName(for: item.rule.pocketId))
                                        .font(store.appFont(size: 14, weight: .semibold))
                                    Text(item.rule.mode == "fixed"
                                         ? (store.isThai ? "ยอดคงที่ " : "Fixed ") + KuraDateHelper.formatMoney(item.rule.value, hideDecimals: store.state.hideDecimals, masked: false)
                                         : "\(Int(item.rule.value))%")
                                        .font(store.appFont(size: 12, weight: .regular))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if totalAmount > 0 {
                                    Text("+" + KuraDateHelper.formatMoney(item.allocated, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(store.appFont(size: 14, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(.green)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    pendingDeleteRuleId = item.rule.id
                                } label: {
                                    Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                                }
                            }
                        }

                        let totalPercentRules = store.state.splitRules.filter { $0.mode != "fixed" }.reduce(0.0) { $0 + $1.value }
                        if totalPercentRules > 100.001 {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 12))
                                Text(store.isThai
                                     ? String(format: "สัดส่วนเปอร์เซ็นต์รวมเกิน 100%% (%.0f%%)", totalPercentRules)
                                     : String(format: "Total percentage exceeds 100%% (%.0f%%)", totalPercentRules))
                                    .font(store.appFont(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(.orange)
                        }

                        if totalAmount > 0 {
                            HStack {
                                Text(store.isThai ? "แบ่งแล้ว / คงเหลือ" : "Allocated / Left")
                                    .font(store.appFont(size: 12, weight: .regular))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(KuraDateHelper.formatMoney(allocatedSum, hideDecimals: store.state.hideDecimals, masked: store.state.privacy) + " / " + KuraDateHelper.formatMoney(unallocatedAmount, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                    .font(store.appFont(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(unallocatedAmount > 0.01 ? .orange : .green)
                            }
                        }
                    }

                    Button {
                        withAnimation(.snappy) { showAddRule.toggle() }
                    } label: {
                        Label(store.isThai ? "เพิ่มกติกาแบ่งเงิน" : "Add Split Rule", systemImage: "plus.circle")
                    }

                    if showAddRule {
                        Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $newPocketId) {
                            ForEach(store.state.pockets) { pk in
                                Text(pk.name).tag(pk.id)
                            }
                        }
                        Picker(store.isThai ? "รูปแบบ" : "Mode", selection: $newMode) {
                            Text("%").tag("percent")
                            Text(store.isThai ? "ยอดคงที่" : "Fixed").tag("fixed")
                        }
                        .pickerStyle(.segmented)
                        TextField(newMode == "fixed" ? (store.isThai ? "จำนวนเงินคงที่" : "Fixed amount") : (store.isThai ? "เปอร์เซ็นต์ (เช่น 20)" : "Percentage"), text: $newValueText)
                            .keyboardType(.decimalPad)
                        Button {
                            let v = Double(newValueText.replacingOccurrences(of: ",", with: "")) ?? 0
                            let pid = newPocketId.isEmpty ? (store.state.pockets.first?.id ?? "") : newPocketId
                            store.addSplitRule(pocketId: pid, mode: newMode, value: v)
                            newValueText = ""
                            showAddRule = false
                        } label: {
                            Text(store.isThai ? "เพิ่มลงสูตร" : "Add Rule")
                                .fontWeight(.semibold)
                        }
                        .disabled((Double(newValueText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0 || store.state.pockets.isEmpty)
                    }
                } header: {
                    Text(store.isThai ? "กติกาการแบ่งเข้ากระเป๋า" : "Allocation Rules")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(store.isThai ? "แบ่งรายรับอัตโนมัติ" : "Split Income")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "แบ่งเงินเลย" : "Distribute") {
                        store.executeSplitIncome(totalAmount: totalAmount, sourceTitle: sourceTitle, date: date)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(totalAmount <= 0 || store.state.splitRules.isEmpty)
                }
            }
            .onAppear {
                if newPocketId.isEmpty {
                    newPocketId = store.state.pockets.first?.id ?? ""
                }
            }
            .alert(
                store.isThai ? "ยืนยันลบสูตรแบ่งเงินนี้?" : "Delete Split Rule?",
                isPresented: Binding(get: { pendingDeleteRuleId != nil }, set: { if !$0 { pendingDeleteRuleId = nil } })
            ) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeleteRuleId = nil }
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let rid = pendingDeleteRuleId { store.deleteSplitRule(id: rid) }
                    pendingDeleteRuleId = nil
                }
            }
        }
    }
}
