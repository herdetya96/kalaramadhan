import Foundation

// Field names match the JSON the web app stores, so both read the same cloud data.

struct DayData: Codable, Equatable {
    var prayerCompleted = [Bool](repeating: false, count: 5)
    var sunnahCompleted: [String: Bool] = [:]

    var prayersDone: Int { prayerCompleted.filter { $0 }.count }
    func has(_ id: String) -> Bool { sunnahCompleted[id] == true }
}

struct QuranProgress: Codable, Equatable { var lastSurah = 1; var lastAyah = 1 }

struct Bookmark: Codable, Equatable, Identifiable {
    var surah: Int
    var surahName: String
    var ayahNumber: Int
    var arabicText: String
    var translation: String
    var id: Int { surah }
}

struct Khatam: Codable, Equatable, Identifiable {
    var id: String
    var startDate: String // ISO 8601, as written by the web app
    var durationDays: Int
    var targetDate: String
    var completed: Bool
    var completedDate: String?
    var checkpointSurah: Int?
    var checkpointSurahName: String?
    var checkpointAyah: Int?

    static func iso(_ date: Date) -> String { date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }
    static func date(_ iso: String) -> Date {
        (try? Date(iso, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(iso, strategy: .iso8601)) ?? .now
    }
    var daysLeft: Int { Int((Self.date(targetDate).timeIntervalSinceNow / 86400).rounded(.up)) }
    var elapsed: Double { min(max(Double(durationDays - daysLeft) / Double(max(durationDays, 1)), 0), 1) }
}

struct Habit: Identifiable { let id, label: String; var emoji = "" }

enum Habits {
    static let prayers = ["Subuh", "Dzuhur", "Ashar", "Maghrib", "Isya"]
    static let sunnah = [
        Habit(id: "dhuha", label: "Sholat Dhuha", emoji: "☀️"),
        Habit(id: "tahajud", label: "Tahajud", emoji: "🌙"),
        Habit(id: "dzikir", label: "Dzikir Pagi/Petang", emoji: "📿"),
        Habit(id: "sedekah", label: "Sedekah", emoji: "💝"),
    ]
    static let puasa = [
        Habit(id: "sahur", label: "Makan Sahur"),
        Habit(id: "puasa", label: "Puasa"),
        Habit(id: "sedekah", label: "Sedekah"),
        Habit(id: "terawih", label: "Sholat Tarawih"),
    ]
}
