import Foundation
import Testing
@testable import Kala

@MainActor final class FakeCloud: CloudStore {
    var rows: [String: [String: Data]] = [:]
    var offline = false
    var onPush: () -> Void = {}
    func pull(user: String) async throws -> [String: Data] { if offline { throw URLError(.notConnectedToInternet) }; return rows[user] ?? [:] }
    func push(_ values: [String: Data], user: String) async throws {
        if offline { throw URLError(.notConnectedToInternet) }
        rows[user, default: [:]].merge(values) { $1 }
        onPush()
    }
}

@MainActor struct SyncTests {
    let cloud = FakeCloud()
    let engine: SyncEngine
    let day = "kala_data_2026-03-01"
    init() {
        let name = "test-\(UUID())"
        engine = SyncEngine(store: UserDefaults(suiteName: name)!, cloud: cloud)
        engine.onPushError = { _ in }
    }
    func json(_ s: String) -> Data { Data("\"\(s)\"".utf8) }

    @Test func guestDataJoinsAccountButCloudWins() async throws {
        engine.save(day, "guest")
        engine.save("kala_data_2026-03-02", "guest")
        cloud.rows["A"] = [day: json("cloud")]
        try await engine.sync("A")
        #expect(engine.load(day) == "cloud")
        #expect(cloud.rows["A"]?["kala_data_2026-03-02"] == json("guest"))
        #expect(!engine.isDue("A"))
    }

    @Test func offlineEditsAreSentLaterAndNotOverwritten() async throws {
        cloud.rows["A"] = [day: json("old")]
        try await engine.sync("A")
        engine.activeUser = "A"
        cloud.offline = true
        engine.save(day, "new")
        await #expect(throws: URLError.self) { try await engine.sync("A") }
        #expect(engine.load(day) == "new" && engine.isDue("A"))
        cloud.offline = false
        try await engine.sync("A")
        #expect(cloud.rows["A"]?[day] == json("new"))
    }

    @Test func accountsOnOneDeviceStaySeparate() async throws {
        engine.save(day, "A")
        try await engine.sync("A")
        try await engine.sync("B")
        #expect((engine.load(day) as String?) == nil)
        #expect(cloud.rows["B"] == nil)
    }

    @Test func editDuringUploadStaysPending() async throws {
        try await engine.sync("A")
        engine.save(day, "1")
        cloud.onPush = { [engine, day, cloud] in cloud.onPush = {}; engine.save(day, "2") }
        try await engine.sync("A")
        #expect(engine.load(day) == "2" && engine.isDue("A"))
    }

    @Test func impossibleDatesNeverSync() {
        #expect(!SyncEngine.isSyncKey("kala_data_2026-02-31"))
        #expect(!SyncEngine.isSyncKey("kala_data_foo"))
        #expect(SyncEngine.isSyncKey("kala_data_2028-02-29"))
    }
}

@MainActor struct LogicTests {
    @Test func webDataDecodes() throws {
        let web = #"{"id":"1","startDate":"2026-02-28T04:41:21.123Z","durationDays":30,"targetDate":"2026-03-30T04:41:21.123Z","completed":false}"#
        let k = try JSONDecoder().decode(Khatam.self, from: Data(web.utf8))
        #expect(abs(Khatam.date(k.targetDate).timeIntervalSince(Khatam.date(k.startDate)) - 30 * 86400) < 1)
        let now = Date(timeIntervalSince1970: 1_772_253_681.5)
        #expect(Khatam.iso(now) == "2026-02-28T04:41:21.500Z")
    }

    @Test func regionsMatch() {
        let prov = ["DKI Jakarta", "D.I. Yogyakarta", "Jawa Barat", "Papua", "Papua Barat"]
        #expect(RegionMatcher.match("Daerah Khusus Ibukota Jakarta", in: prov) == "DKI Jakarta")
        #expect(RegionMatcher.match("Daerah Istimewa Yogyakarta", in: prov) == "D.I. Yogyakarta")
        #expect(RegionMatcher.match("Papua Barat Daya", in: prov) == "Papua Barat")
        let kab = ["Kab. Bandung", "Kab. Bandung Barat", "Kota Bandung"]
        #expect(RegionMatcher.match("Kabupaten Bandung", in: kab) == "Kab. Bandung")
        #expect(RegionMatcher.match("Bandung", in: kab) == "Kota Bandung")
        #expect(RegionMatcher.match("Kota Jakarta Selatan", in: ["Kab. Kepulauan Seribu", "Kota Jakarta"]) == "Kota Jakarta")
        #expect(RegionMatcher.match("Selangor", in: prov) == nil)
    }

    @Test func ramadanAndQibla() {
        let feb8 = Day.cal.date(from: DateComponents(year: 2027, month: 2, day: 8, hour: 12))!
        #expect(Hijri.ramadanDay(feb8) == 1)
        #expect(Hijri.ramadan(for: Day.add(-40, to: feb8)).days.first.map(Day.key) == "2027-02-08")
        #expect(abs(Qibla.bearing(from: Coords(lat: -6.2, lon: 106.8)) - 295.1) < 0.5) // Jakarta
        #expect(Library.shared.juz.count == 30 && Library.shared.surahTranslations.count == 114)
    }

    @Test func nextPrayerWrapsToTomorrow() {
        let night = Day.cal.date(bySettingHour: 23, minute: 0, second: 0, of: .now)!
        let next = NextPrayer.find(at: night, in: DaySchedule.estimate.prayers)
        #expect(next?.name == "Subuh" && next?.seconds == (5 * 60 + 35) * 60)
    }

    @Test func bismillahIsRemovedFromFirstAyah() {
        #expect(QuranAPI.stripBismillah("بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ قُلْ هُوَ") == "قُلْ هُوَ")
        #expect(QuranAPI.stripBismillah("قُلْ هُوَ اللّٰهُ اَحَدٌ") == "قُلْ هُوَ اللّٰهُ اَحَدٌ")
    }
}
