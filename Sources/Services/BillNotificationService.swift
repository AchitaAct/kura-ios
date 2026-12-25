import Foundation
import UserNotifications

enum BillNotificationService {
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

        let curMonth = KuraDateHelper.currentMonthKey()
        for bill in bills where !bill.isYearly && bill.lastPaidMonth != curMonth {
            let reminderDay = min(28, max(1, bill.dueDay - 1))
            var dc = DateComponents()
            dc.day = reminderDay
            dc.hour = 9
            dc.minute = 0

            let content = UNMutableNotificationContent()
            content.title = isThai ? "แจ้งเตือนบิลใกล้ครบกำหนด" : "Upcoming Bill Reminder"
            let amtStr = KuraDateHelper.formatMoney(bill.amount, hideDecimals: false, masked: false)
            content.body = isThai
                ? "\(bill.name) (\(amtStr)) ครบกำหนดวันที่ \(bill.dueDay)"
                : "\(bill.name) (\(amtStr)) is due on day \(bill.dueDay)"
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
            let req = UNNotificationRequest(identifier: "kura_bill_\(bill.id)", content: content, trigger: trigger)
            try? await center.add(req)
        }
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
