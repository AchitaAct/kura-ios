import SwiftUI
import PhotosUI

struct QuickLogSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss

    var editing: KuraTransaction? = nil
    var initialType: KuraTxType = .expense
    var initialPocketId: String? = nil

    @State private var txType: KuraTxType = .expense
    @State private var amountText: String = ""
    @State private var title: String = ""
    @State private var note: String = ""
    @State private var pocketId: String = ""
    @State private var toPocketId: String = ""
    @State private var date: Date = Date()

    @State private var selectedPhoto: PhotosPickerItem? = nil
    @State private var isScanningSlip: Bool = false
    @State private var slipMessage: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker(store.isThai ? "ประเภท" : "Type", selection: $txType) {
                    ForEach(KuraTxType.allCases) { t in
                        Text(t.label(isThai: store.isThai)).tag(t)
                    }
                }
                .pickerStyle(.segmented)

                if editing == nil {
                    Section {
                        PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                            HStack(spacing: 10) {
                                Image(systemName: isScanningSlip ? "sparkle.magnifyingglass" : "doc.viewfinder.fill")
                                    .foregroundStyle(KuraPalette.accent)
                                    .font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(isScanningSlip
                                         ? (store.isThai ? "กำลังอ่านสลิปด้วย Apple Vision..." : "Scanning slip with Apple Vision...")
                                         : (store.isThai ? "สแกนสลิปธนาคารจากรูปภาพ" : "Scan Bank Slip from Photos"))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(store.isThai ? "ดึงยอดเงิน วันที่ และผู้รับอัตโนมัติ (ประมวลผลในเครื่อง)" : "Auto-fills amount, date & payee on-device")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isScanningSlip {
                                    ProgressView()
                                }
                            }
                        }
                        if !slipMessage.isEmpty {
                            Text(slipMessage)
                                .font(.caption)
                                .foregroundStyle(KuraPalette.accent)
                        }
                    }
                }

                Section(store.isThai ? "รายละเอียด" : "Details") {
                    TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.title2.weight(.bold))
                    TextField(store.isThai ? "ชื่อรายการ (เช่น ข้าวกลางวัน)" : "Title", text: $title)
                    DatePicker(store.isThai ? "วันที่" : "Date", selection: $date, displayedComponents: .date)
                    TextField(store.isThai ? "หมายเหตุ (ถ้ามี)" : "Note (optional)", text: $note)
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

                if let editing {
                    Section {
                        Button(role: .destructive) {
                            store.deleteTransaction(id: editing.id)
                            dismiss()
                        } label: {
                            Label(store.isThai ? "ลบรายการนี้" : "Delete Transaction", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? (store.isThai ? "บันทึกรายการ" : "Quick Log") : (store.isThai ? "แก้ไขรายการ" : "Edit Transaction"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        let clean = amountText.replacingOccurrences(of: ",", with: "")
                        if let amt = Double(clean), amt > 0 {
                            if let editing {
                                store.updateTransaction(
                                    id: editing.id,
                                    title: title,
                                    amount: amt,
                                    type: txType,
                                    pocketId: pocketId,
                                    toPocketId: txType == .transfer ? toPocketId : nil,
                                    date: date,
                                    note: note
                                )
                            } else {
                                store.logTransaction(
                                    title: title,
                                    amount: amt,
                                    type: txType,
                                    pocketId: pocketId,
                                    toPocketId: txType == .transfer ? toPocketId : nil,
                                    date: date,
                                    note: note
                                )
                            }
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled((Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0 || pocketId.isEmpty)
                }
            }
            .onChange(of: selectedPhoto) { _, newItem in
                guard let newItem else { return }
                Task {
                    isScanningSlip = true
                    defer { isScanningSlip = false }
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        let result = await SlipScannerService.scan(imageData: data)
                        if let amt = result.amount {
                            amountText = String(format: "%.2f", amt)
                            slipMessage = store.isThai
                                ? "สแกนสำเร็จ: พบยอด " + KuraDateHelper.formatMoney(amt, hideDecimals: false, masked: false)
                                : "Scanned amount: " + KuraDateHelper.formatMoney(amt, hideDecimals: false, masked: false)
                        } else {
                            slipMessage = store.isThai ? "ไม่พบยอดเงินในรูป ลองกรอกเองได้เลย" : "No amount detected — please enter manually"
                        }
                        if let scannedTitle = result.title, title.isEmpty {
                            title = scannedTitle
                        }
                        if let scannedDate = result.date {
                            date = scannedDate
                        }
                    }
                }
            }
            .onAppear {
                if let editing {
                    txType = KuraTxType(rawValue: editing.type) ?? .expense
                    amountText = String(format: "%.2f", editing.amount)
                    title = editing.title
                    note = editing.note ?? ""
                    pocketId = editing.pocketId
                    toPocketId = editing.toPocketId ?? store.state.pockets.first(where: { $0.id != editing.pocketId })?.id ?? editing.pocketId
                    date = KuraDateHelper.date(from: editing.date)
                } else {
                    txType = initialType
                    if let initialPocketId, !initialPocketId.isEmpty {
                        pocketId = initialPocketId
                    } else if pocketId.isEmpty {
                        pocketId = store.state.pockets.first?.id ?? ""
                    }
                    if toPocketId.isEmpty {
                        toPocketId = store.state.pockets.first(where: { $0.id != pocketId })?.id ?? pocketId
                    }
                }
            }
        }
    }
}
