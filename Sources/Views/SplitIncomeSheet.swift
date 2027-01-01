import SwiftUI

struct SplitIncomeSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var amountText: String = ""
    @State private var sourceTitle: String = ""
    @State private var date: Date = Date()
    @State private var pendingDeleteRuleId: String? = nil

    // Add new rule state
    @State private var newPocketId: String = ""
    @State private var newMode: String = "percent"
    @State private var newValueText: String = ""
    @State private var showAddRule: Bool = false

    // Edit existing rule state
    @State private var editingRuleId: String? = nil
    @State private var editPocketId: String = ""
    @State private var editMode: String = "percent"
    @State private var editValueText: String = ""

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

    private var totalPercentRules: Double {
        store.state.splitRules.filter { $0.mode != "fixed" }.reduce(0.0) { $0 + $1.value }
    }

    private func beginEditing(_ rule: KuraSplitRule) {
        withAnimation(.snappy) {
            showAddRule = false
            editingRuleId = rule.id
            editPocketId = rule.pocketId
            editMode = rule.mode
            editValueText = rule.value.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f", rule.value)
                : String(format: "%.2f", rule.value)
        }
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
                            if editingRuleId == item.rule.id {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Text(store.isThai ? "แก้ไขสูตรแบ่งเงิน" : "Edit Split Rule")
                                            .font(store.appFont(size: 13, weight: .bold))
                                            .foregroundStyle(store.accentColor)
                                        Spacer()
                                        Button(store.isThai ? "ยกเลิก" : "Cancel") {
                                            withAnimation(.snappy) { editingRuleId = nil }
                                        }
                                        .font(store.appFont(size: 12, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .buttonStyle(.plain)
                                    }

                                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $editPocketId) {
                                        ForEach(store.selectablePockets(including: editPocketId)) { pk in
                                            Text(pk.name).tag(pk.id)
                                        }
                                    }

                                    Picker(store.isThai ? "รูปแบบ" : "Mode", selection: $editMode) {
                                        Text("%").tag("percent")
                                        Text(store.isThai ? "ยอดคงที่" : "Fixed").tag("fixed")
                                    }
                                    .pickerStyle(.segmented)

                                    TextField(editMode == "fixed" ? (store.isThai ? "จำนวนเงินคงที่" : "Fixed amount") : (store.isThai ? "เปอร์เซ็นต์ (เช่น 20)" : "Percentage"), text: $editValueText)
                                        .keyboardType(.decimalPad)

                                    HStack(spacing: 12) {
                                        Button {
                                            let v = Double(editValueText.replacingOccurrences(of: ",", with: "")) ?? 0
                                            store.updateSplitRule(id: item.rule.id, pocketId: editPocketId, mode: editMode, value: v)
                                            withAnimation(.snappy) { editingRuleId = nil }
                                        } label: {
                                            Text(store.isThai ? "บันทึกสูตร" : "Save Rule")
                                                .font(store.appFont(size: 13, weight: .bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 7)
                                                .background(store.accentColor, in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled((Double(editValueText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0 || editPocketId.isEmpty)

                                        Spacer()

                                        Button(role: .destructive) {
                                            pendingDeleteRuleId = item.rule.id
                                        } label: {
                                            Label(store.isThai ? "ลบสูตรนี้" : "Delete", systemImage: "trash")
                                                .font(store.appFont(size: 12, weight: .semibold))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                            } else {
                                Button {
                                    beginEditing(item.rule)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(store.pocketName(for: item.rule.pocketId))
                                                .font(store.appFont(size: 14, weight: .semibold))
                                                .foregroundStyle(.primary)
                                            Text(item.rule.mode == "fixed"
                                                 ? (store.isThai ? "ยอดคงที่ " : "Fixed ") + KuraDateHelper.formatMoney(item.rule.value, hideDecimals: store.state.hideDecimals, masked: false)
                                                 : (item.rule.value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(item.rule.value))%" : String(format: "%.1f%%", item.rule.value)))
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
                                        Image(systemName: "pencil")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        pendingDeleteRuleId = item.rule.id
                                    } label: {
                                        Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                                    }
                                                .tint(.red)
                                    Button {
                                        beginEditing(item.rule)
                                    } label: {
                                        Label(store.isThai ? "แก้ไข" : "Edit", systemImage: "pencil")
                                    }
                                    .tint(.blue)
                                }
                            }
                        }

                        if totalPercentRules > 0 {
                            HStack(spacing: 6) {
                                Image(systemName: totalPercentRules > 100.001 ? "exclamationmark.triangle.fill" : (abs(totalPercentRules - 100.0) < 0.01 ? "checkmark.circle.fill" : "chart.pie.fill"))
                                    .font(.system(size: 12))
                                Text(totalPercentRules > 100.001
                                     ? (store.isThai
                                        ? String(format: "สัดส่วนเปอร์เซ็นต์รวมเกิน 100%% (%.0f%%)", totalPercentRules)
                                        : String(format: "Total percentage exceeds 100%% (%.0f%%)", totalPercentRules))
                                     : (store.isThai
                                        ? String(format: "จัดสรรสัดส่วนรวม %.0f%%", totalPercentRules)
                                        : String(format: "Total percentage allocated: %.0f%%", totalPercentRules)))
                                    .font(store.appFont(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(totalPercentRules > 100.001 ? .orange : (abs(totalPercentRules - 100.0) < 0.01 ? .green : .secondary))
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
                        withAnimation(.snappy) {
                            editingRuleId = nil
                            showAddRule.toggle()
                        }
                    } label: {
                        Label(store.isThai ? "เพิ่มกติกาแบ่งเงิน" : "Add Split Rule", systemImage: "plus.circle")
                    }

                    if showAddRule {
                        Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $newPocketId) {
                            ForEach(store.visiblePockets) { pk in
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
                            let pid = newPocketId.isEmpty ? (store.visiblePockets.first?.id ?? "") : newPocketId
                            store.addSplitRule(pocketId: pid, mode: newMode, value: v)
                            newValueText = ""
                            showAddRule = false
                        } label: {
                            Text(store.isThai ? "เพิ่มลงสูตร" : "Add Rule")
                                .fontWeight(.semibold)
                        }
                        .disabled((Double(newValueText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0 || store.visiblePockets.isEmpty)
                    }
                } header: {
                    Text(store.isThai ? "กติกาการแบ่งเข้ากระเป๋า (แตะเพื่อแก้ไข)" : "Allocation Rules (Tap to Edit)")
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
                        let count = previewAllocations.filter { $0.allocated > 0 }.count
                        store.executeSplitIncome(totalAmount: totalAmount, sourceTitle: sourceTitle, date: date)
                        if count > 0 {
                            store.showSyncToast(store.isThai ? "แบ่งเงินเข้า \(count) กระเป๋าแล้ว" : "Split into \(count) pockets")
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(totalAmount <= 0 || store.state.splitRules.isEmpty)
                }
            }
            .onAppear {
                if newPocketId.isEmpty {
                    newPocketId = store.visiblePockets.first?.id ?? ""
                }
            }
            .alert(
                store.isThai ? "ยืนยันลบสูตรแบ่งเงินนี้?" : "Delete Split Rule?",
                isPresented: Binding(get: { pendingDeleteRuleId != nil }, set: { if !$0 { pendingDeleteRuleId = nil } })
            ) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) { pendingDeleteRuleId = nil }
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let rid = pendingDeleteRuleId {
                        if editingRuleId == rid { editingRuleId = nil }
                        store.deleteSplitRule(id: rid)
                    }
                    pendingDeleteRuleId = nil
                }
            }
        }
    }
}
