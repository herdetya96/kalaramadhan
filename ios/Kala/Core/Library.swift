import Foundation

struct Doa: Decodable, Identifiable { let id: Int; let title, category, arabic, latin, translation: String }
struct Trivia: Decodable { let text, category, emoji: String }
struct Juz: Decodable, Identifiable {
    let number, startSurah, startAyah, endSurah, endAyah: Int
    var id: String { "juz-\(number)" }
}

struct Library: Decodable {
    let juz: [Juz]
    let surahTranslations: [String]
    let doa: [Doa]
    let ramadanTrivia, generalTrivia: [Trivia]

    static let shared: Library = {
        let url = Bundle.main.url(forResource: "content", withExtension: "json")!
        return try! JSONDecoder().decode(Library.self, from: Data(contentsOf: url))
    }()

    func trivia(for date: Date) -> Trivia {
        if let day = Hijri.ramadanDay(date) { return ramadanTrivia[(day - 1) % ramadanTrivia.count] }
        return generalTrivia[Day.cal.ordinality(of: .day, in: .year, for: date)! % generalTrivia.count]
    }
}
