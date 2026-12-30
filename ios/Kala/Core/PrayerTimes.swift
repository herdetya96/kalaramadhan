import Foundation

struct Prayer: Equatable, Identifiable {
    let name, time: String
    var id: String { name }
    var minutes: Int { let p = time.split(separator: ":").compactMap { Int($0) }; return p.count == 2 ? p[0] * 60 + p[1] : 0 }
}

struct Region: Codable, Equatable { var provinsi, kabkota: String }
struct Coords: Codable, Equatable { var lat, lon: Double }

struct DaySchedule: Codable, Equatable {
    let tanggal: Int
    let imsak, subuh, terbit, dzuhur, ashar, maghrib, isya: String

    var prayers: [Prayer] {
        [("Imsak", imsak), ("Subuh", subuh), ("Terbit", terbit), ("Dzuhur", dzuhur), ("Ashar", ashar), ("Maghrib", maghrib), ("Isya", isya)]
            .map { Prayer(name: $0.0, time: $0.1) }
    }
    /// Rough Jakarta times, shown only until real ones are available.
    static let estimate = DaySchedule(tanggal: 0, imsak: "04:25", subuh: "04:35", terbit: "05:50", dzuhur: "11:55", ashar: "15:15", maghrib: "17:50", isya: "19:05")
}

/// Kemenag schedule by city from EQuran.id, with Aladhan by coordinates as the fallback.
enum PrayerAPI {
    private struct Reply<T: Decodable>: Decodable { let code: Int; let data: T }
    private struct Month: Decodable { let jadwal: [DaySchedule] }
    private struct Timings: Decodable { let timings: [String: String] }

    static func provinces() async throws -> [String] {
        try await get("https://equran.id/api/v2/shalat/provinsi", [:], cache: "provinsi")
    }

    static func cities(in provinsi: String) async throws -> [String] {
        try await get("https://equran.id/api/v2/shalat/kabkota", ["provinsi": provinsi], cache: "kabkota-\(provinsi)")
    }

    static func month(_ region: Region, containing date: Date) async throws -> [DaySchedule] {
        let c = Day.cal.dateComponents([.year, .month], from: date)
        let reply: Month = try await get("https://equran.id/api/v2/shalat", [
            "provinsi": region.provinsi, "kabkota": region.kabkota, "bulan": "\(c.month!)", "tahun": "\(c.year!)",
        ], cache: "shalat-\(region.provinsi)-\(region.kabkota)-\(c.year!)-\(c.month!)")
        return reply.jadwal
    }

    static func day(_ date: Date, region: Region?, coords: Coords?) async -> DaySchedule? {
        let day = Day.cal.component(.day, from: date)
        if let region, let match = try? await month(region, containing: date).first(where: { $0.tanggal == day }) { return match }
        guard let coords else { return nil }
        let c = Day.cal.dateComponents([.year, .month], from: date)
        let stamp = String(format: "%02d-%02d-%04d", day, c.month!, c.year!)
        let place = String(format: "%.2f,%.2f", coords.lat, coords.lon)
        guard let t: Timings = try? await get("https://api.aladhan.com/v1/timings/\(stamp)", [
            "latitude": "\(coords.lat)", "longitude": "\(coords.lon)", "method": "20",
        ], cache: "aladhan-\(stamp)-\(place)") else { return nil }
        func time(_ k: String) -> String { String((t.timings[k] ?? "00:00").prefix(5)) }
        return DaySchedule(tanggal: day, imsak: time("Imsak"), subuh: time("Fajr"), terbit: time("Sunrise"), dzuhur: time("Dhuhr"), ashar: time("Asr"), maghrib: time("Maghrib"), isya: time("Isha"))
    }

    private static func get<T: Decodable>(_ url: String, _ query: [String: String], cache name: String) async throws -> T {
        try await JSONCache.fetch(url, query, cache: name) { (r: Reply<T>) in r.code == 200 ? r.data : nil }
    }
}

/// Fetches JSON and keeps the raw reply on disk, so schedules and surahs keep working offline.
enum JSONCache {
    private static let folder: URL = {
        let url = URL.cachesDirectory.appending(path: "api")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func fetch<Reply: Decodable, T>(_ url: String, _ query: [String: String] = [:], cache name: String, unwrap: (Reply) -> T?) async throws -> T {
        let file = folder.appending(path: name.replacing("/", with: "_") + ".json")
        if let data = try? Data(contentsOf: file), let reply = try? JSONDecoder().decode(Reply.self, from: data), let value = unwrap(reply) { return value }
        var request = URLRequest(url: URL(string: url)!.appending(queryItems: query.map { URLQueryItem(name: $0.key, value: $0.value) }))
        request.timeoutInterval = 15
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let value = unwrap(try JSONDecoder().decode(Reply.self, from: data)) else { throw URLError(.badServerResponse) }
        try? data.write(to: file)
        return value
    }
}

/// Finds the Kemenag province/city for the names Apple's geocoder returns.
enum RegionMatcher {
    private static let generic: Set<String> = ["daerah", "khusus", "ibukota", "istimewa", "provinsi", "kabupaten", "kota", "kab", "administrasi", "dki", "di"]

    static func match(_ name: String, in options: [String]) -> String? {
        let n = normalize(name)
        guard !n.isEmpty else { return nil }
        if let exact = options.first(where: { normalize($0) == n }) { return exact }
        // Longest option first, so "Papua Barat Daya" finds "Papua Barat" before "Papua".
        let sorted = options.sorted { $0.count > $1.count }
        if let inside = sorted.first(where: { n.contains(normalize($0)) }) { return inside }
        // A bare name such as "Bandung" is the city, not the regency.
        let holders = options.filter { normalize($0).contains(n) }
        if let holder = holders.first(where: { $0.hasPrefix("Kota") }) ?? holders.first { return holder }
        let words = n.split(separator: " ").map(String.init).filter { $0.count > 2 && !generic.contains($0) }
        return sorted.first { option in words.contains { normalize(option).split(separator: " ").contains(Substring($0)) } }
    }

    private static func normalize(_ s: String) -> String {
        s.lowercased().replacing("kabupaten", with: "kab").replacing(".", with: "").split(separator: " ").joined(separator: " ")
    }
}
