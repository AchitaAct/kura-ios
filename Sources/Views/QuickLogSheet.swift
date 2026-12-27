import SwiftUI
import PhotosUI

/// Distinctive Kura Warm Editorial Transaction Sheet (replaces stock gray Apple Form).
/// Features centered tactile amount card, multi-line expandable note field, 1-tap #tag chips,
/// horizontal color-coded pocket chips, and clean Thai date formatting.
struct QuickLogSheet: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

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
    @State private var showTagManager: Bool = false
    @State private var showDeleteConfirm: Bool = false

    private var activeTypeColor: Color {
        switch txType {
        case .income: return Color(hex: "#10B981")
        case .transfer: return Color(hex: "#3B82F6")
        case .expense: return store.accentColor
        }
    }

    private var parsedAmount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
    }

    private func hasExactTag(_ tag: String) -> Bool {
        let lower = tag.lowercased()
        return KuraStore.extractHashtags(from: note).contains { $0.lowercased() == lower }
    }

    private func toggleTagInNote(_ tag: String) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = tag.lowercased()
        if hasExactTag(tag) {
            let parts = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init).filter { token in
                token.lowercased() != lower
            }
            note = parts.joined(separator: " ")
        } else {
            note = trimmed.isEmpty ? tag : "\(trimmed) \(tag)"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. Native Apple iOS 26 Segmented Control
                    Picker(store.isThai ? "ประเภท" : "Type", selection: $txType) {
                        ForEach(KuraTxType.allCases) { t in
                            Text(t.label(isThai: store.isThai)).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)

                    // 2. Hero Tactile Amount Card
                    VStack(spacing: 6) {
                        Text(store.isThai ? "จำนวนเงิน" : "Amount")
                            .font(store.appFont(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)

                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(txType == .income ? "+" : (txType == .expense ? "-" : ""))
                                .font(store.appFont(size: 28, weight: .bold))
                                .foregroundStyle(activeTypeColor)

                            TextField("0.00", text: $amountText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .font(store.appFont(size: 38, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Color.primary)
                        }
                        .padding(.horizontal, 12)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .padding(.horizontal, 16)
                    .kuraCardGlass(cornerRadius: 22)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(activeTypeColor.opacity(0.32), lineWidth: 1.2)
                    )

                    // 3. Optional Slip Scanner Banner (New Transaction only)
                    if editing == nil {
                        PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                            HStack(spacing: 12) {
                                Image(systemName: isScanningSlip ? "sparkle.magnifyingglass" : "doc.viewfinder.fill")
                                    .font(.title3)
                                    .foregroundStyle(store.accentColor)
                                    .frame(width: 38, height: 38)
                                    .background(store.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(isScanningSlip
                                         ? (store.isThai ? "กำลังอ่านสลิปด้วย Apple Vision..." : "Scanning slip...")
                                         : (store.isThai ? "สแกนสลิปธนาคารจากรูปภาพ" : "Scan Bank Slip from Photos"))
                                        .font(store.appFont(size: 14, weight: .semibold))
                                        .foregroundStyle(Color.primary)
                                    Text(slipMessage.isEmpty
                                         ? (store.isThai ? "ดึงยอดเงิน วันที่ และชื่อรายการอัตโนมัติ" : "Auto-fills amount, date & title on-device")
                                         : slipMessage)
                                        .font(store.appFont(size: 11, weight: .regular))
                                        .foregroundStyle(slipMessage.isEmpty ? Color.secondary : store.accentColor)
                                }
                                Spacer()
                                if isScanningSlip {
                                    ProgressView()
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(13)
                            .kuraCardGlass(cornerRadius: 18)
                        }
                        .buttonStyle(.plain)
                    }

                    // 4. Title, Date & Multi-line Expandable Note Card
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.isThai ? "ชื่อรายการ" : "Title")
                                .font(store.appFont(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                            TextField(store.isThai ? "เช่น ข้าวกลางวัน, ค่ารถ, กาแฟ" : "e.g. Lunch, Coffee, Transit", text: $title)
                                .font(store.appFont(size: 15, weight: .medium))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 11)
                                .background(KuraPalette.canvas(for: scheme), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }

                        HStack {
                            Label(store.isThai ? "วันที่" : "Date", systemImage: "calendar")
                                .font(store.appFont(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            DatePicker("", selection: $date, displayedComponents: .date)
                                .labelsHidden()
                                .environment(\.locale, Locale(identifier: store.isThai ? "th_TH" : "en_US"))
                                .environment(\.calendar, Calendar(identifier: (store.isThai && store.useBuddhistEra) ? .buddhist : .gregorian))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(KuraPalette.canvas(for: scheme), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.isThai ? "หมายเหตุ (พิมพ์ยาวได้หลายบรรทัด)" : "Note (multi-line)")
                                .font(store.appFont(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                            TextField(store.isThai ? "รายละเอียดเพิ่มเติม หรือใส่ #แท็ก..." : "Additional details or #tags...", text: $note, axis: .vertical)
                                .lineLimit(3...)
                                .font(store.appFont(size: 14, weight: .regular))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 11)
                                .background(KuraPalette.canvas(for: scheme), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }

                        // 1-Tap #Tag Chips
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(store.isThai ? "ติด #แท็กด่วน" : "Quick #Tags")
                                    .font(store.appFont(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    showTagManager = true
                                } label: {
                                    Text(store.isThai ? "+ จัดการแท็ก" : "+ Manage Tags")
                                        .font(store.appFont(size: 11, weight: .semibold))
                                        .foregroundStyle(store.accentColor)
                                }
                                .buttonStyle(.plain)
                            }

                            if !store.allHashtags.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 7) {
                                        ForEach(store.allHashtags, id: \.self) { tag in
                                            let isSelected = hasExactTag(tag)
                                            let tagColor = store.colorHex(forHashtag: tag).map { Color(hex: $0) } ?? store.accentColor
                                            Button {
                                                toggleTagInNote(tag)
                                            } label: {
                                                Text(tag)
                                                    .font(store.appFont(size: 12, weight: .semibold))
                                                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                                                    .padding(.horizontal, 11)
                                                    .padding(.vertical, 6)
                                                    .background(
                                                        Capsule().fill(isSelected ? tagColor : KuraPalette.canvas(for: scheme))
                                                    )
                                                    .overlay(
                                                        Capsule().strokeBorder(isSelected ? Color.clear : tagColor.opacity(0.35), lineWidth: 1)
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                    .kuraCardGlass(cornerRadius: 20)

                    // 5. Horizontal Pocket Selector Chips
                    VStack(alignment: .leading, spacing: 12) {
                        pocketChipSelector(
                            header: txType == .transfer
                                ? (store.isThai ? "จากกระเป๋า" : "From Pocket")
                                : (store.isThai ? "เลือกกระเป๋าเงิน" : "Select Pocket"),
                            selection: $pocketId
                        )

                        if txType == .transfer {
                            Divider()
                            pocketChipSelector(
                                header: store.isThai ? "ไปยังกระเป๋า" : "To Pocket",
                                selection: $toPocketId
                            )
                            if !toPocketId.isEmpty && toPocketId == pocketId {
                                HStack(spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 12))
                                    Text(store.isThai ? "กรุณาเลือกกระเป๋าปลายทางคนละใบกับต้นทาง" : "Please pick a different destination pocket")
                                        .font(store.appFont(size: 12, weight: .semibold))
                                }
                                .foregroundStyle(.orange)
                                .padding(.top, 2)
                            }
                        }
                    }
                    .padding(16)
                    .kuraCardGlass(cornerRadius: 20)

                    // 6. Delete Button (Edit mode)
                    if let editing {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "trash.fill")
                                Text(store.isThai ? "ลบรายการนี้" : "Delete Transaction")
                                    .font(store.appFont(size: 15, weight: .semibold))
                            }
                            .foregroundStyle(Color.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.red.opacity(0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(KuraAmbientBackdrop())
            .scrollDismissesKeyboard(.interactively)
            .kuraKeyboardDoneToolbar(isThai: store.isThai)
            .navigationTitle(editing == nil
                             ? (store.isThai ? "บันทึกรายการ" : "Quick Log")
                             : (store.isThai ? "แก้ไขรายการ" : "Edit Transaction"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.isThai ? "ยกเลิก" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isThai ? "บันทึก" : "Save") {
                        if parsedAmount > 0 {
                            if let editing {
                                store.updateTransaction(
                                    id: editing.id,
                                    title: title,
                                    amount: parsedAmount,
                                    type: txType,
                                    pocketId: pocketId,
                                    toPocketId: (txType == .transfer && !toPocketId.isEmpty) ? toPocketId : nil,
                                    date: date,
                                    note: note
                                )
                            } else {
                                store.logTransaction(
                                    title: title,
                                    amount: parsedAmount,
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
                    .fontWeight(.bold)
                    .disabled(parsedAmount <= 0 || pocketId.isEmpty || (txType == .transfer && !(editing?.type == "transfer" && (editing?.toPocketId?.isEmpty ?? true) && toPocketId.isEmpty) && (toPocketId.isEmpty || toPocketId == pocketId)))
                }
            }
            .alert(store.isThai ? "ยืนยันลบรายการนี้?" : "Delete Transaction?", isPresented: $showDeleteConfirm) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                Button(store.isThai ? "ลบ" : "Delete", role: .destructive) {
                    if let editing {
                        store.deleteTransaction(id: editing.id)
                    }
                    dismiss()
                }
            }
            .sheet(isPresented: $showTagManager) {
                TagManagerSheet()
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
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
                    toPocketId = (editing.type == "transfer" && (editing.toPocketId?.isEmpty ?? true)) ? "" : (editing.toPocketId ?? store.state.pockets.first(where: { $0.id != editing.pocketId })?.id ?? editing.pocketId)
                    date = KuraDateHelper.date(from: editing.date)
                } else {
                    txType = initialType
                    if let initialPocketId, !initialPocketId.isEmpty {
                        pocketId = initialPocketId
                    } else if pocketId.isEmpty {
                        pocketId = store.visiblePockets.first?.id ?? store.state.pockets.first?.id ?? ""
                    }
                    if toPocketId.isEmpty || toPocketId == pocketId {
                        let pool = store.visiblePockets.isEmpty ? store.state.pockets : store.visiblePockets
                        toPocketId = pool.first(where: { $0.id != pocketId })?.id ?? store.state.pockets.first(where: { $0.id != pocketId })?.id ?? pocketId
                    }
                }
            }
        }
    }

    private func pocketChipSelector(header: String, selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(header)
                .font(store.appFont(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.selectablePockets(including: selection.wrappedValue)) { p in
                        let active = selection.wrappedValue == p.id
                        let pColor = Color(hex: p.color)
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                selection.wrappedValue = p.id
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(active ? Color.white : pColor)
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.name)
                                        .font(store.appFont(size: 13, weight: .semibold))
                                        .lineLimit(1)
                                    Text(KuraDateHelper.formatMoney(p.balance, hideDecimals: store.state.hideDecimals, masked: store.state.privacy))
                                        .font(store.appFont(size: 10, weight: .medium))
                                        .monospacedDigit()
                                        .opacity(active ? 0.9 : 0.65)
                                }
                            }
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(active ? pColor : KuraPalette.canvas(for: scheme))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(active ? Color.clear : pColor.opacity(0.32), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
