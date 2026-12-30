import Foundation

struct Surah: Decodable, Identifiable {
    let nomor: Int
    let nama, namaLatin, tempatTurun, arti: String
    let jumlahAyat: Int
    var id: String { "surah-\(nomor)" } // distinct from Juz ids: both lists share one lazy stack
    var meaning: String { Library.shared.surahTranslations[nomor - 1] }
}

struct Ayah: Identifiable, Equatable {
    let surah: Int
    let surahName: String
    let number: Int
    let arabic, latin, translation: String
    var id: String { "\(surah):\(number)" }
}

enum QuranAPI {
    private struct List: Decodable { let data: [Surah] }
    private struct Detail: Decodable { let data: Body }
    private struct Body: Decodable { let namaLatin: String; let ayat: [Verse] }
    private struct Verse: Decodable { let nomorAyat: Int; let teksArab, teksLatin, teksIndonesia: String }

    static func surahs() async throws -> [Surah] {
        try await JSONCache.fetch("https://equran.id/api/v2/surat", cache: "surat") { (r: List) in r.data }
    }

    static func ayahs(surah: Int) async throws -> [Ayah] {
        let body = try await JSONCache.fetch("https://equran.id/api/v2/surat/\(surah)", cache: "surat-\(surah)") { (r: Detail) in r.data }
        return body.ayat.map { v in
            let opening = v.nomorAyat == 1 && surah != 1 && surah != 9
            return Ayah(surah: surah, surahName: body.namaLatin, number: v.nomorAyat,
                        arabic: opening ? stripBismillah(v.teksArab) : v.teksArab, latin: v.teksLatin, translation: v.teksIndonesia)
        }
    }

    static func ayahs(juz: Juz) async throws -> [Ayah] {
        var all: [Ayah] = []
        for surah in juz.startSurah...juz.endSurah {
            all += try await ayahs(surah: surah).filter {
                (surah != juz.startSurah || $0.number >= juz.startAyah) && (surah != juz.endSurah || $0.number <= juz.endAyah)
            }
        }
        return all
    }

    /// Some sources prefix the first ayah with the bismillah, which the reader already shows on its own.
    static func stripBismillah(_ text: String) -> String {
        func isMark(_ s: Unicode.Scalar) -> Bool {
            switch s.value { case 0x064B...0x0670, 0x06D6...0x06ED, 0x08F0...0x08FF, 0x0640: true; default: false }
        }
        let target = Array("بسماللهالرحمنالرحيم".unicodeScalars)
        var matched = 0
        let scalars = text.unicodeScalars
        for i in scalars.indices {
            let s = scalars[i]
            if isMark(s) || s.properties.isWhitespace { continue }
            if matched == target.count { return String(scalars[i...]) }
            let base: Unicode.Scalar = s.value == 0x0671 ? "\u{0627}" : s.value == 0x06CC ? "\u{064A}" : s
            guard base == target[matched] else { return text }
            matched += 1
        }
        return text
    }
}
