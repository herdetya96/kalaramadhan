import Foundation
import UserNotifications

struct NextPrayer: Equatable {
    let name, time: String
    let seconds: Int

    static func find(at now: Date, in prayers: [Prayer]) -> NextPrayer? {
        let wajib = prayers.filter { Habits.prayers.contains($0.name) }
        guard let first = wajib.first else { return nil }
        let c = Day.cal.dateComponents([.hour, .minute, .second], from: now)
        let second = (c.hour! * 60 + c.minute!) * 60 + c.second!
        if let p = wajib.first(where: { $0.minutes * 60 > second }) { return NextPrayer(name: p.name, time: p.time, seconds: p.minutes * 60 - second) }
        return NextPrayer(name: first.name, time: first.time, seconds: first.minutes * 60 + 86400 - second)
    }
}

enum Adzan {
    // iOS keeps at most 64 scheduled notifications per app: 12 days of 5 prayers. Refreshed whenever the app opens.
    private static let days = 12

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func cancel() { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }

    static func reschedule(region: Region?, coords: Coords?, place: String) async {
        var requests: [UNNotificationRequest] = []
        for offset in 0..<days {
            let date = Day.add(offset, to: .now)
            // Only real schedules; never notify at an estimated time.
            guard let schedule = await PrayerAPI.day(date, region: region, coords: coords) else { continue }
            for prayer in schedule.prayers where Habits.prayers.contains(prayer.name) {
                var when = Day.cal.dateComponents([.year, .month, .day], from: date)
                when.hour = prayer.minutes / 60
                when.minute = prayer.minutes % 60
                guard let fire = Day.cal.date(from: when), fire > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Waktunya \(prayer.name)"
                content.body = "Pukul \(prayer.time)" + (place.isEmpty ? "" : " di \(place)")
                content.sound = .default
                requests.append(UNNotificationRequest(identifier: "\(Day.key(date))-\(prayer.name)", content: content,
                                                      trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
        guard !requests.isEmpty else { return } // offline without a cache: keep what is already scheduled
        cancel()
        for r in requests { try? await UNUserNotificationCenter.current().add(r) }
    }
}
