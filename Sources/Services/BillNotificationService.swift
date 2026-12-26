import Foundation
import UserNotifications

enum BillNotificationService {
    private static let gregorian = Calendar(identifier: .gregorian)

    private static let monthTokens: [(String, Int)] = [
        ("มกราคม", 1), ("ม.ค.", 1), ("january", 1), ("jan", 1),
        ("กุมภาพันธ์", 2), ("ก.พ.", 2), ("february", 2), ("feb", 2),
        ("มีนาคม", 3), ("มี.ค.", 3), ("march", 3), ("mar", 3),
        ("เมษายน", 4), ("เม.ย.", 4), ("april", 4), ("apr", 4),
        ("พฤษภาคม", 5), ("พ.ค.", 5), ("may", 5),
        ("มิถุนายน", 6), ("มิ.ย.", 6), ("june", 6), ("jun", 6),
        ("กรกฎาคม", 7), ("ก.ค.", 7), ("july", 7), ("jul", 7),
        ("สิงหาคม", 8), ("ส.ค.", 8), ("august", 8), ("aug", 8),
        ("กันยายน", 9), ("ก.ย.", 9), ("september", 9), ("sep", 9),
        ("ตุลาคม", 10), ("ต.ค.", 10), ("october", 10), ("oct", 10),
        ("พฤศจิกายน", 11), ("พ.ย.", 11), ("november", 11), ("nov", 11),
        ("ธันวาคม", 12), ("ธ.ค.", 12), ("december", 12), ("dec", 12)
    ]

    private static func parseMonth(from dueText: String?) -> Int? {
        guard let raw = dueText?.lowercased(), !raw.isEmpty else { return nil }
        for (tok, m) in monthTokens where raw.contains(tok) {
            return m
        }
        return nil
    }

    static func requestAndSchedule(bills: [KuraBill], isThai: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return false }
        await reschedule(bills: bills, isThai: isThai)
        return true
    }

    static func reschedule(bills: [KuraBill], isThai: Bool) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let now = Date()
        let curMonth = KuraDateHelper.currentMonthKey()
        let nextMonthDate = gregorian.date(byAdding: .month, value: 1, to: now) ?? now
        let nextMonthComps = gregorian.dateComponents([.year, .month], from: nextMonthDate)

        for bill in bills {
            let reminderDay = min(28, max(1, bill.dueDay - 1))
            let amtStr = KuraDateHelper.formatMoney(bill.amount, hideDecimals: false, masked: false)

            let content = UNMutableNotificationContent()
            content.title = isThai ? "แจ้งเตือนบิลใกล้ครบกำหนด" : "Upcoming Bill Reminder"
            content.sound = .default

            if bill.isYearly {
                // Schedule recurring annual reminder 1 day before dueDay in dueMonth
                let targetMonth = parseMonth(from: bill.dueText) ?? gregorian.component(.month, from: now)
                var dc = DateComponents()
                dc.calendar = gregorian
                dc.month = targetMonth
                dc.day = reminderDay
                dc.hour = 9
                dc.minute = 0

                let dueLabel = (bill.dueText?.isEmpty == false) ? (bill.dueText ?? "") : "\(bill.dueDay)"
                content.body = isThai
                    ? "\(bill.name) (\(amtStr)) บิลรายปี ครบกำหนด \(dueLabel)"
                    : "\(bill.name) (\(amtStr)) yearly bill due \(dueLabel)"

                let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
                let req = UNNotificationRequest(identifier: "kura_bill_yearly_\(bill.id)", content: content, trigger: trigger)
                try? await center.add(req)
                continue
            }

            content.body = isThai
                ? "\(bill.name) (\(amtStr)) ครบกำหนดวันที่ \(bill.dueDay)"
                : "\(bill.name) (\(amtStr)) is due on day \(bill.dueDay)"

            if bill.lastPaidMonth == curMonth {
                // Already paid this month -> schedule next month's reminder so it still fires next cycle without nagging this month
                var dc = DateComponents()
                dc.calendar = gregorian
                dc.year = nextMonthComps.year
                dc.month = nextMonthComps.month
                dc.day = reminderDay
                dc.hour = 9
                dc.minute = 0

                let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: false)
                let req = UNNotificationRequest(identifier: "kura_bill_next_\(bill.id)", content: content, trigger: trigger)
                try? await center.add(req)
            } else {
                // Unpaid this month -> repeating monthly reminder
                var dc = DateComponents()
                dc.calendar = gregorian
                dc.day = reminderDay
                dc.hour = 9
                dc.minute = 0

                let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
                let req = UNNotificationRequest(identifier: "kura_bill_\(bill.id)", content: content, trigger: trigger)
                try? await center.add(req)
            }
        }
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
