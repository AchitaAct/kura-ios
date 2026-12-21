import SwiftUI

struct QuickLogSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    @State private var txType: KuraTxType = .expense
    @State private var amountText: String = ""
    @State private var title: String = ""
    @State private var pocketId: String = ""
    @State private var toPocketId: String = ""
    @State private var date: Date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Picker(store.isThai ? "ประเภท" : "Type", selection: $txType) {
                    ForEach(KuraTxType.allCases) { t in
                        Text(t.label(isThai: store.isThai)).tag(t)
                    }
                }
                .pickerStyle(.segmented)

                Section(store.isThai ? "รายละเอียด" : "Details") {
                    TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.title2.weight(.bold))
                    TextField(store.isThai ? "ชื่อรายการ (เช่น ข้าวกลางวัน)" : "Title", text: $title)
                    DatePicker(store.isThai ? "วันที่" : "Date", selection: $date, displayedComponents: .date)
                }

                Section(store.isThai ? "กระเป๋าเงิน" : "Pocket") {
                    Picker(txType == .transfer ? (store.isThai ? "จากกระเป๋า" : "From") : (store.isThai ? "กระเป๋า" : "Pocket"), selection: $pocketId) {
                        ForEach(store.state.pockets) { p in
                            Text(p.name).tag(p.id)
                        }
                    }
                    if txType == .transfer {
                        Picker(store.isThai ? "ไปยังกระเป๋า" : "To", selection: $toPocketId) {
                            ForEach(store.state.pockets) { p in
                                Text(p.name).tag(p.id)
                            }
                        }
                    }
                }
            }
            .navigationTitle(store.isThai ? "บันทึกรายการ" : "Quick Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let clean = amountText.replacingOccurrences(of: ",", with: "")
                        if let amt = Double(clean), amt > 0 {
                            store.logTransaction(
                                title: title,
                                amount: amt,
                                type: txType,
                                pocketId: pocketId,
                                toPocketId: txType == .transfer ? toPocketId : nil,
                                date: date
                            )
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled((Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0)
                }
            }
            .onAppear {
                if pocketId.isEmpty { pocketId = store.state.pockets.first?.id ?? "" }
                if toPocketId.isEmpty { toPocketId = store.state.pockets.dropFirst().first?.id ?? pocketId }
            }
        }
    }
}
