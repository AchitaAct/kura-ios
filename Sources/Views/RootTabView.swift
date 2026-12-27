import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var store: KuraStore
    @ObservedObject private var deepLink = KuraDeepLinkCenter.shared

    @State private var selectedTab: Int = 0
    @State private var planSection: Int = 0
    @State private var quickLogType: KuraTxType? = nil
    @State private var showSplitIncome: Bool = false

    @State private var homePopTrigger: Int = 0
    @State private var statsPopTrigger: Int = 0
    @State private var goalsPopTrigger: Int = 0
    @State private var planPopTrigger: Int = 0
    @State private var settingsPopTrigger: Int = 0

    private var tabSelectionBinding: Binding<Int> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                if newTab == selectedTab {
                    switch newTab {
                    case 0: homePopTrigger += 1
                    case 1: statsPopTrigger += 1
                    case 2: goalsPopTrigger += 1
                    case 3: planPopTrigger += 1
                    case 4: settingsPopTrigger += 1
                    default: break
                    }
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

                StatsView(popToTopTrigger: statsPopTrigger, onOpenQuickLog: { type in quickLogType = type })
                    .tag(1)
                    .tabItem {
                        Label(store.isThai ? "สรุป" : "Summary", systemImage: "chart.pie.fill")
                    }

                GoalsView(popToTopTrigger: goalsPopTrigger)
                    .tag(2)
                    .tabItem {
                        Label(store.isThai ? "เป้าหมาย" : "Goals", systemImage: "target")
                    }

                PlanView(section: $planSection, popToTopTrigger: planPopTrigger)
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

            // Floating Sync Success Toast (top banner)
            if !store.syncToastMessage.isEmpty {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.green)
                        Text(store.syncToastMessage)
                            .font(store.appFont(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .kuraLiquidCapsule(interactive: false)
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    .padding(.top, 8)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }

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
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: store.syncToastMessage)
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
        .sensoryFeedback(.selection, trigger: selectedTab)
        .onAppear {
            if let pending = deepLink.pendingQuickLogType {
                quickLogType = pending
                deepLink.pendingQuickLogType = nil
            }
        }
        .onChange(of: deepLink.pendingQuickLogType) { _, pending in
            if let pending {
                quickLogType = pending
                deepLink.pendingQuickLogType = nil
            }
        }
    }
}
