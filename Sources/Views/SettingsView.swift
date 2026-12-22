import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: KuraStore
    @State private var showPushConfirm: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section(store.isThai ? "การแสดงผล" : "Appearance") {
                    Picker(store.isThai ? "โหมดสี" : "Theme", selection: $store.appearanceMode) {
                        Text(store.isThai ? "มืด" : "Dark").tag("dark")
                        Text(store.isThai ? "สว่าง" : "Light").tag("light")
                        Text(store.isThai ? "ตามเครื่อง" : "System").tag("system")
                    }
                    .pickerStyle(.segmented)

                    Toggle(store.isThai ? "ซ่อนตัวเลขยอดเงิน" : "Hide Balances", isOn: $store.state.privacy)
                        .onChange(of: store.state.privacy) { _, _ in store.saveLocal() }

                    Toggle(store.isThai ? "ซ่อนทศนิยม (.00)" : "Hide Decimals (.00)", isOn: $store.state.hideDecimals)
                        .onChange(of: store.state.hideDecimals) { _, _ in store.saveLocal() }

                    Button {
                        store.toggleLanguage()
                    } label: {
                        HStack {
                            Text(store.isThai ? "ภาษา" : "Language")
                            Spacer()
                            Text(store.isThai ? "ไทย" : "English")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section(store.isThai ? "ทางลัดและข้อมูล" : "Shortcuts & Data") {
                    NavigationLink {
                        PresetsManagerView()
                            .environmentObject(store)
                    } label: {
                        HStack {
                            Label(store.isThai ? "จัดการปุ่มลัดด่วน (Presets)" : "Quick Presets", systemImage: "bolt.fill")
                            Spacer()
                            Text("\(store.state.presets.count)")
                                .foregroundStyle(.secondary)
                        }
                    }

                    ShareLink(
                        item: store.exportJSONString(),
                        subject: Text("Kura Backup \(KuraDateHelper.todayISO())"),
                        message: Text("Kura Personal Finance JSON Backup")
                    ) {
                        Label(store.isThai ? "ส่งออกไฟล์สำรอง (Export JSON)" : "Export Backup (JSON)", systemImage: "square.and.arrow.up")
                    }
                }

                Section {
                    TextField("Google Apps Script URL (Code.gs)", text: $store.gasURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("PIN", text: $store.gasPIN)

                    HStack(spacing: 12) {
                        Button {
                            Task { await store.pullFromGoogleSheet() }
                        } label: {
                            Label(store.isThai ? "ดึงจาก Sheet" : "Pull", systemImage: "arrow.down.circle")
                        }
                        .disabled(!store.hasCloudSync || store.isSyncing)

                        Spacer()

                        Button {
                            showPushConfirm = true
                        } label: {
                            Label(store.isThai ? "ส่งขึ้น Sheet" : "Push", systemImage: "arrow.up.circle")
                        }
                        .disabled(!store.hasCloudSync || store.isSyncing || !store.hasHydratedFromCloud)
                    }

                    if !store.lastSyncMessage.isEmpty {
                        Text(store.lastSyncMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(store.isThai ? "ซิงก์ Google Sheet (ทางเลือกเสริม)" : "Google Sheet Sync (Optional)")
                } footer: {
                    Text(store.isThai ? "เพื่อความปลอดภัย ปุ่ม 'ส่งขึ้น Sheet' จะเปิดให้กดได้หลังจาก 'ดึงจาก Sheet' สำเร็จแล้วเท่านั้น" : "For safety, Push is enabled only after pulling the latest data from Google Sheet.")
                }

                Section(store.isThai ? "เกี่ยวกับแอป" : "About") {
                    LabeledContent("Version", value: "0.4.0 (Mega Update)")
                    LabeledContent("Engine", value: "SwiftUI + iOS 26 Liquid Glass")
                }
            }
            .navigationTitle(store.isThai ? "ตั้งค่า" : "Settings")
            .alert(
                store.isThai ? "ยืนยันส่งข้อมูลขึ้น Google Sheet?" : "Push changes to Google Sheet?",
                isPresented: $showPushConfirm
            ) {
                Button(store.isThai ? "ยกเลิก" : "Cancel", role: .cancel) {}
                Button(store.isThai ? "ส่งขึ้น Sheet" : "Push") {
                    Task { await store.pushToGoogleSheet() }
                }
            } message: {
                Text(store.isThai ? "ระบบจะอัปเดตข้อมูลล่าสุดจากเครื่องขึ้นไปยัง Google Sheet โดยยังคงตัวป้องกันข้อมูลซ้ำซ้อนไว้" : "This will sync your current changes to Google Sheet with stale-client protection enabled.")
            }
        }
    }
}

private struct PresetsManagerView: View {
    @EnvironmentObject private var store: KuraStore
    @State private var label: String = ""
    @State private var amountText: String = ""
    @State private var pocketId: String = ""
    @State private var txType: KuraTxType = .expense

    var body: some View {
        Form {
            Section(store.isThai ? "เพิ่มปุ่มลัดใหม่" : "Add Quick Preset") {
                TextField(store.isThai ? "ชื่อปุ่ม (เช่น กาแฟ 55)" : "Label (e.g. Coffee 55)", text: $label)
                TextField(store.isThai ? "จำนวนเงิน" : "Amount", text: $amountText)
                    .keyboardType(.decimalPad)
                Picker(store.isThai ? "ประเภท" : "Type", selection: $txType) {
                    Text(store.isThai ? "รายจ่าย" : "Expense").tag(KuraTxType.expense)
                    Text(store.isThai ? "รายรับ" : "Income").tag(KuraTxType.income)
                }
                .pickerStyle(.segmented)
                if !store.state.pockets.isEmpty {
                    Picker(store.isThai ? "กระเป๋า" : "Pocket", selection: $pocketId) {
                        ForEach(store.state.pockets) { pk in
                            Text(pk.name).tag(pk.id)
                        }
                    }
                }
                Button {
                    let amt = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
                    let pid = pocketId.isEmpty ? (store.state.pockets.first?.id ?? "") : pocketId
                    store.addPreset(label: label, amount: amt, pocketId: pid, type: txType)
                    label = ""
                    amountText = ""
                } label: {
                    Label(store.isThai ? "เพิ่มปุ่มลัด" : "Add Preset", systemImage: "plus.circle.fill")
                        .fontWeight(.semibold)
                }
                .disabled(label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0) <= 0 || store.state.pockets.isEmpty)
            }

            Section(store.isThai ? "ปุ่มลัดที่มีอยู่" : "Saved Presets") {
                if store.state.presets.isEmpty {
                    Text(store.isThai ? "ยังไม่มีปุ่มลัด" : "No presets yet")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.state.presets) { pr in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pr.label).font(.subheadline.weight(.semibold))
                                Text(store.pocketName(for: pr.pocketId))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(KuraDateHelper.formatMoney(pr.amount, hideDecimals: store.state.hideDecimals, masked: false))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                store.deletePreset(id: pr.id)
                            } label: {
                                Label(store.isThai ? "ลบ" : "Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(store.isThai ? "ปุ่มลัดด่วน" : "Quick Presets")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if pocketId.isEmpty { pocketId = store.state.pockets.first?.id ?? "" }
        }
    }
}
