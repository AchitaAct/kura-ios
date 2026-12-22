import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: KuraStore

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
                            Task { await store.pushToGoogleSheet() }
                        } label: {
                            Label(store.isThai ? "ส่งขึ้น Sheet" : "Push", systemImage: "arrow.up.circle")
                        }
                        .disabled(!store.hasCloudSync || store.isSyncing)
                    }

                    if !store.lastSyncMessage.isEmpty {
                        Text(store.lastSyncMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(store.isThai ? "ซิงก์ Google Sheet (ทางเลือกเสริม)" : "Google Sheet Sync (Optional)")
                } footer: {
                    Text(store.isThai ? "แอปเก็บข้อมูลในเครื่องเป็นหลักโดยอัตโนมัติ หากใส่ URL ของ Code.gs จะซิงก์ข้อมูลชุดเดียวกับ Kura เว็บได้ทันที" : "Data is stored locally by default. Optionally paste your Code.gs URL to sync with Kura Web.")
                }

                Section(store.isThai ? "เกี่ยวกับแอป" : "About") {
                    LabeledContent("Version", value: "0.3.0 (Phase 3 Native iOS)")
                    LabeledContent("Engine", value: "SwiftUI + iOS 26 Liquid Glass")
                }
            }
            .navigationTitle(store.isThai ? "ตั้งค่า" : "Settings")
        }
    }
}
