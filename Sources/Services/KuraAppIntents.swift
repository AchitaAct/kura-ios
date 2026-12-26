import Foundation
import AppIntents

@MainActor
final class KuraDeepLinkCenter: ObservableObject {
    static let shared = KuraDeepLinkCenter()
    @Published var pendingQuickLogType: KuraTxType? = nil
    @Published var shouldSkipSplash: Bool = false

    func triggerQuickLog(_ type: KuraTxType = .expense) {
        shouldSkipSplash = true
        pendingQuickLogType = type
    }
}

struct OpenQuickLogIntent: AppIntent {
    static var title: LocalizedStringResource = "บันทึกด่วนใน Kura"
    static var description = IntentDescription("เปิดหน้าบันทึกรายรับ-รายจ่ายด่วนในแอป Kura ทันที (รองรับปุ่ม Action Button และคำสั่งลัด)")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        KuraDeepLinkCenter.shared.triggerQuickLog(.expense)
        return .result()
    }
}

struct GetKuraBalanceIntent: AppIntent {
    static var title: LocalizedStringResource = "เช็กยอดเงินรวมใน Kura"
    static var description = IntentDescription("อ่านยอดเงินรวมทุกกระเป๋าจากแอป Kura")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let url = dir?.appendingPathComponent("kura_local_state.json")
        guard let url,
              let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(KuraLocalState.self, from: data) else {
            return .result(dialog: "ยังไม่มีข้อมูลยอดเงินใน Kura")
        }
        let total = state.pockets.filter { !($0.hidden ?? false) }.reduce(0.0) { $0 + $1.balance }
        let formatted = KuraDateHelper.formatMoney(total, hideDecimals: state.hideDecimals, masked: false)
        let isThai = state.lang == "th"
        let msg = isThai
            ? "ยอดเงินรวมใน Kura ตอนนี้คือ \(formatted)"
            : "Your Kura total balance is \(formatted)"
        return .result(dialog: IntentDialog(stringLiteral: msg))
    }
}

struct KuraAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenQuickLogIntent(),
            phrases: [
                "บันทึกใน \(.applicationName)",
                "จดรายจ่ายใน \(.applicationName)",
                "Quick log in \(.applicationName)"
            ],
            shortTitle: "บันทึกด่วน",
            systemImageName: "plus.circle.fill"
        )
        AppShortcut(
            intent: GetKuraBalanceIntent(),
            phrases: [
                "เช็กยอดใน \(.applicationName)",
                "ยอดเงินใน \(.applicationName)",
                "Check balance in \(.applicationName)"
            ],
            shortTitle: "เช็กยอดรวม",
            systemImageName: "wallet.bifold.fill"
        )
    }
}
