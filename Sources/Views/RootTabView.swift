import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var store: KuraStore
    @State private var selectedTab: Int = 0
    @State private var showQuickLog: Bool = false

    var body: some View {
        tabContainer
            .tint(KuraPalette.accent)
            .sheet(isPresented: $showQuickLog) {
                QuickLogSheet()
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
    }

    @ViewBuilder
    private var tabContainer: some View {
        if #available(iOS 26.0, *) {
            TabView(selection: $selectedTab) {
                Tab(store.isThai ? "ภาพรวม" : "Home", systemImage: "house.fill", value: 0) {
                    OverviewView(onOpenQuickLog: { showQuickLog = true })
                }
                Tab(store.isThai ? "สถิติ" : "Stats", systemImage: "chart.pie.fill", value: 1) {
                    StatsView()
                }
                Tab(store.isThai ? "เป้าหมาย" : "Goals", systemImage: "target", value: 2) {
                    GoalsView()
                }
                Tab(store.isThai ? "วางแผน" : "Plan", systemImage: "list.bullet.rectangle.portrait.fill", value: 3) {
                    PlanView()
                }
                Tab(store.isThai ? "ตั้งค่า" : "Settings", systemImage: "gearshape.fill", value: 4) {
                    SettingsView()
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            TabView(selection: $selectedTab) {
                OverviewView(onOpenQuickLog: { showQuickLog = true })
                    .tabItem { Label(store.isThai ? "ภาพรวม" : "Home", systemImage: "house.fill") }
                    .tag(0)
                StatsView()
                    .tabItem { Label(store.isThai ? "สถิติ" : "Stats", systemImage: "chart.pie.fill") }
                    .tag(1)
                GoalsView()
                    .tabItem { Label(store.isThai ? "เป้าหมาย" : "Goals", systemImage: "target") }
                    .tag(2)
                PlanView()
                    .tabItem { Label(store.isThai ? "วางแผน" : "Plan", systemImage: "list.bullet.rectangle.portrait.fill") }
                    .tag(3)
                SettingsView()
                    .tabItem { Label(store.isThai ? "ตั้งค่า" : "Settings", systemImage: "gearshape.fill") }
                    .tag(4)
            }
        }
    }
}
