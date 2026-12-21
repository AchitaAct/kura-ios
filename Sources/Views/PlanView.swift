import SwiftUI

struct PlanView: View {
    @EnvironmentObject private var store: KuraStore
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 44))
                    .foregroundStyle(KuraPalette.accent)
                Text(store.isThai ? "วางแผน บิล ช้อปปิ้ง และหนี้" : "Bills, Shopping & Debts")
                    .font(.headline)
                Text(store.isThai ? "เฟส 1 เก็บและซิงก์ข้อมูลทั้งหมดไว้ครบในพื้นหลังแล้ว\nหน้าจัดการบิลและหนี้จะเพิ่มในเฟส 2 ครับ" : "Phase 1 safely preserves all bills, shopping & debts during sync. Full UI arrives in Phase 2.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KuraPalette.canvas(for: scheme).ignoresSafeArea())
            .navigationTitle(store.isThai ? "วางแผน" : "Plan")
        }
    }
}
