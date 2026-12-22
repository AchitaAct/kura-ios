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
                    LabeledContent("Version", value: "0.3.1 (Safe Sheet Sync)")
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
