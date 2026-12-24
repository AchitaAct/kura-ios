import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var store: KuraStore

    @State private var selectedTab: Int = 0
    @State private var planSection: Int = 0
    @State private var quickLogType: KuraTxType? = nil
    @State private var showSplitIncome: Bool = false

    @State private var homePopTrigger: Int = 0
    @State private var settingsPopTrigger: Int = 0

    private var tabSelectionBinding: Binding<Int> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                if newTab == selectedTab {
                    if newTab == 0 { homePopTrigger += 1 }
                    if newTab == 4 { settingsPopTrigger += 1 }
                } else {
                    selectedTab = newTab
                }
            }
        )
    }

    private func navigateToPlan(section: Int) {
        planSection = section
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedTab = 3
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: tabSelectionBinding) {
                OverviewView(
                    popToTopTrigger: homePopTrigger,
                    onOpenQuickLog: { type in quickLogType = type },
                    onOpenSplitIncome: { showSplitIncome = true },
                    onNavigatePlan: { sec in navigateToPlan(section: sec) },
                    onNavigateSummary: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedTab = 1
                        }
                    }
                )
                .tag(0)
                .tabItem {
                    Label(store.isThai ? "ภาพรวม" : "Home", systemImage: "house.fill")
                }

                StatsView(onOpenQuickLog: { type in quickLogType = type })
                    .tag(1)
                    .tabItem {
                        Label(store.isThai ? "สรุป" : "Summary", systemImage: "chart.pie.fill")
                    }

                GoalsView()
                    .tag(2)
                    .tabItem {
                        Label(store.isThai ? "เป้าหมาย" : "Goals", systemImage: "target")
                    }

                PlanView(section: $planSection)
                    .tag(3)
                    .tabItem {
                        Label(store.isThai ? "วางแผน" : "Plan", systemImage: "doc.text.fill")
                    }

                SettingsView(popToRootTrigger: settingsPopTrigger)
                    .tag(4)
                    .tabItem {
                        Label(store.isThai ? "ตั้งค่า" : "Settings", systemImage: "gearshape.fill")
                    }
            }
            .tint(store.accentColor)

            // Floating Liquid Glass 5-second Undo Toast
            if store.lastDeletedTx != nil {
                HStack(spacing: 12) {
                    Image(systemName: "trash.slash.fill")
                        .font(store.appFont(size: 14, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                    Text(store.undoMessage)
                        .font(store.appFont(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            store.undoDeleteTransaction()
                        }
                    } label: {
                        Text(store.isThai ? "เลิกทำ" : "Undo")
                            .font(store.appFont(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .kuraLiquidCapsule(tint: store.accentColor, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .kuraLiquidCapsule(interactive: false)
                .padding(.horizontal, 18)
                .padding(.bottom, 68)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: store.lastDeletedTx?.id)
        .sheet(item: $quickLogType) { txType in
            QuickLogSheet(initialType: txType)
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSplitIncome) {
            SplitIncomeSheet()
                .environmentObject(store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}
