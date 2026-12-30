import Foundation
import Supabase

enum Backend {
    // The publishable key is meant to ship in apps; row level security protects the data.
    static let client = SupabaseClient(
        supabaseURL: URL(string: "https://iwavjqawqqehtyuprast.supabase.co")!,
        supabaseKey: "sb_publishable_SVmWOsxa4DVEVgqOGJKKVA_H4CXIJNU",
        options: .init(auth: .init(emitLocalSessionAsInitialSession: true))
    )
}

struct SupabaseCloud: CloudStore {
    private static let columns = [
        "kala_quran_progress": "quran_progress",
        "kala_quran_bookmarks": "quran_bookmarks",
        "kala_quran_khatam": "quran_khatam",
    ]
    private static let page = 500 // the API returns at most 1000 rows per request

    private struct DayRow: Codable { var user_id: String?; let date: String; let data: AnyJSON }

    func pull(user: String) async throws -> [String: Data] {
        let db = Backend.client
        var result: [String: Data] = [:]
        var from = 0
        while true {
            let rows: [DayRow] = try await db.from("daily_data").select("date, data").eq("user_id", value: user)
                .order("date").range(from: from, to: from + Self.page - 1).execute().value
            for row in rows { result[SyncEngine.dayPrefix + row.date] = try JSONEncoder().encode(row.data) }
            if rows.count < Self.page { break }
            from += Self.page
        }
        let users: [[String: AnyJSON]] = try await db.from("user_data").select().eq("user_id", value: user).execute().value
        for (key, column) in Self.columns {
            if let value = users.first?[column], !value.isNil { result[key] = try JSONEncoder().encode(value) }
        }
        return result
    }

    func push(_ values: [String: Data], user: String) async throws {
        let db = Backend.client
        var days: [DayRow] = []
        var row: [String: AnyJSON] = [:]
        for (key, data) in values {
            let json = try JSONDecoder().decode(AnyJSON.self, from: data)
            if let column = Self.columns[key] { row[column] = json }
            else { days.append(DayRow(user_id: user, date: String(key.dropFirst(SyncEngine.dayPrefix.count)), data: json)) }
        }
        for start in stride(from: 0, to: days.count, by: Self.page) {
            try await db.from("daily_data").upsert(Array(days[start..<min(start + Self.page, days.count)])).execute()
        }
        if !row.isEmpty {
            row["user_id"] = .string(user)
            try await db.from("user_data").upsert(row).execute()
        }
    }
}
