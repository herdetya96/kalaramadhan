import Foundation

/// Gregorian helpers. Data is keyed by local day, the same "yyyy-MM-dd" the web app uses.
enum Day {
    static var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "id_ID")
        c.firstWeekday = 1 // Minggu
        return c
    }

    static func key(_ date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func add(_ n: Int, to date: Date, _ unit: Calendar.Component = .day) -> Date {
        cal.date(byAdding: unit, value: n, to: date)!
    }

    static func week(of date: Date) -> [Date] {
        let start = add(1 - cal.component(.weekday, from: date), to: date)
        return (0..<7).map { add($0, to: start) }
    }

    /// `template` such as "EEEEdMMMMyyyy"; the locale decides order and punctuation.
    static func text(_ date: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }
}

enum Hijri {
    private static let months = [
        "Muharram", "Safar", "Rabi'ul Awal", "Rabi'ul Akhir", "Jumadil Awal", "Jumadil Akhir",
        "Rajab", "Sya'ban", "Ramadan", "Syawal", "Dzulqa'dah", "Dzulhijjah",
    ]
    // Umm al-Qura. The government's sighting (sidang isbat) can still differ by a day.
    private static let cal = Calendar(identifier: .islamicUmmAlQura)

    static func text(_ date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return "\(c.day!) \(months[c.month! - 1]) \(c.year!)H"
    }

    static func ramadanDay(_ date: Date) -> Int? {
        let c = cal.dateComponents([.month, .day], from: date)
        return c.month == 9 ? c.day : nil
    }

    /// The Ramadan that contains `date`, or the next one.
    static func ramadan(for date: Date) -> (year: Int, days: [Date]) {
        let c = cal.dateComponents([.year, .month], from: date)
        let year = c.month! <= 9 ? c.year! : c.year! + 1
        let start = cal.date(from: DateComponents(year: year, month: 9, day: 1, hour: 12))!
        let count = cal.range(of: .day, in: .month, for: start)!.count
        return (year, (0..<count).map { Day.add($0, to: start) })
    }
}
