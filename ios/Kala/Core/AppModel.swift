import AuthenticationServices
import CoreLocation
import CryptoKit
import Observation
import Supabase
import SwiftUI

@Observable final class AppModel {
    static let shared = AppModel()

    @ObservationIgnored let engine = SyncEngine(store: .standard, cloud: SupabaseCloud())
    @ObservationIgnored private let defaults = UserDefaults.standard
    let location = LocationService()

    private var revision = 0 // bumped on every data change so views re-read
    private(set) var today = Date.now
    private(set) var user: User?
    private(set) var isSyncing = false
    private(set) var isLocating = false
    var message: String?

    var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "kala_onboarded") } }
    var theme: String { didSet { defaults.set(theme, forKey: "kala-theme") } }
    private(set) var adzanOn: Bool { didSet { defaults.set(adzanOn, forKey: "kala_adzan") } }
    private(set) var region: Region? { didSet { store(region, "kala-imsakiyah-location") } }
    private(set) var coords: Coords? { didSet { store(coords, "kala-user-coords") } }
    private(set) var placeName: String { didSet { defaults.set(placeName, forKey: "kala-user-location") } }

    private init() {
        onboarded = defaults.bool(forKey: "kala_onboarded")
        theme = defaults.string(forKey: "kala-theme") ?? "system"
        adzanOn = defaults.bool(forKey: "kala_adzan")
        placeName = defaults.string(forKey: "kala-user-location") ?? ""
        region = engine.load("kala-imsakiyah-location")
        coords = engine.load("kala-user-coords")
        engine.onChange = { [weak self] in self?.revision += 1 }
    }

    // MARK: Data

    func day(_ date: Date) -> DayData { _ = revision; return engine.load(SyncEngine.dayPrefix + Day.key(date)) ?? DayData() }
    func update(_ date: Date, _ change: (inout DayData) -> Void) {
        var d = day(date)
        change(&d)
        save(SyncEngine.dayPrefix + Day.key(date), d)
    }
    func toggle(_ id: String, on date: Date) { update(date) { $0.sunnahCompleted[id] = !$0.has(id) } }

    var progress: QuranProgress {
        get { _ = revision; return engine.load("kala_quran_progress") ?? QuranProgress() }
        set { save("kala_quran_progress", newValue) }
    }
    var bookmarks: [Bookmark] {
        get { _ = revision; return engine.load("kala_quran_bookmarks") ?? [] }
        set { save("kala_quran_bookmarks", newValue) }
    }
    var khatams: [Khatam] {
        get { _ = revision; return engine.load("kala_quran_khatam") ?? [] }
        set { save("kala_quran_khatam", newValue) }
    }

    /// Consecutive days up to today; today may still be open.
    func streak(_ done: (DayData) -> Bool) -> Int {
        var date = done(day(today)) ? today : Day.add(-1, to: today)
        var count = 0
        while done(day(date)) { count += 1; date = Day.add(-1, to: date) }
        return count
    }

    private func save(_ key: String, _ value: some Encodable) { engine.save(key, value); revision += 1 }
    private func store(_ value: (some Encodable)?, _ key: String) { defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key) }

    // MARK: Lifecycle

    /// Follows the account for as long as the app runs.
    func watchAccount() async {
        for await (event, session) in Backend.client.auth.authStateChanges {
            guard [.initialSession, .signedIn, .signedOut, .tokenRefreshed, .userUpdated].contains(event) else { continue }
            let changed = user?.id != session?.user.id
            user = session?.user
            engine.activeUser = userID
            if changed { await syncIfDue() }
        }
    }

    func becameActive() async {
        if Day.key(today) != Day.key(.now) { today = .now }
        await syncIfDue()
        if onboarded, coords == nil, !location.denied { await locate() }
        await refreshAdzan()
    }

    private var userID: String? { user?.id.uuidString.lowercased() }

    private func syncIfDue() async {
        guard let id = userID, engine.isDue(id) else { return }
        do { try await engine.sync(id) } catch { print("[Kala Sync] failed, will retry:", error) }
    }

    func syncNow() async {
        guard let id = userID, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do { try await engine.sync(id); message = "Data berhasil disinkronkan" } catch { message = "Gagal sinkronisasi. Cek koneksi internetmu." }
    }

    // MARK: Account

    static func newNonce() -> String { UUID().uuidString + UUID().uuidString }
    static func hashed(_ nonce: String) -> String { SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined() }

    func signIn(_ result: Result<ASAuthorization, Error>, nonce: String) async {
        do {
            guard let apple = try result.get().credential as? ASAuthorizationAppleIDCredential,
                  let token = apple.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else { throw URLError(.userAuthenticationRequired) }
            let session = try await Backend.client.auth.signInWithIdToken(credentials: .init(provider: .apple, idToken: token, nonce: nonce))
            // Apple sends the name only the first time.
            let name = apple.fullName.map { PersonNameComponentsFormatter.localizedString(from: $0, style: .default) } ?? ""
            if !name.isEmpty { user = try? await Backend.client.auth.update(user: UserAttributes(data: ["display_name": .string(name)])) }
            else { user = session.user }
            engine.activeUser = userID
            await syncIfDue()
            onboarded = true
        } catch let error as ASAuthorizationError where error.code == .canceled {
        } catch {
            print("[Kala] sign in failed:", error)
            message = "Gagal masuk dengan Apple, coba lagi."
        }
    }

    func signOut() async { try? await Backend.client.auth.signOut(scope: .local) }

    func deleteAccount() async {
        do {
            try await Backend.client.rpc("delete_account").execute()
            await signOut()
            engine.reset()
            onboarded = false
        } catch { message = "Gagal menghapus akun. Cek koneksi internetmu, lalu coba lagi." }
    }

    var displayName: String {
        if case .string(let name)? = user?.userMetadata["display_name"] { return name }
        return "Pengguna Kala"
    }

    // MARK: Place and prayer times

    /// Real schedule for the day, or nil when there is no location or connection yet.
    func schedule(for date: Date) async -> DaySchedule? { await PrayerAPI.day(date, region: region, coords: coords) }

    @discardableResult func locate() async -> Bool {
        isLocating = true
        defer { isLocating = false }
        guard let spot = await location.locate() else { return false }
        coords = Coords(lat: spot.coordinate.latitude, lon: spot.coordinate.longitude)
        guard let mark = try? await CLGeocoder().reverseGeocodeLocation(spot, preferredLocale: Locale(identifier: "id_ID")).first else { return true }
        let city = mark.subAdministrativeArea ?? mark.locality ?? ""
        placeName = mark.locality ?? city
        region = nil // outside Indonesia there is no match, and coordinates are used
        if mark.isoCountryCode == "ID", let state = mark.administrativeArea,
           let prov = RegionMatcher.match(state, in: (try? await PrayerAPI.provinces()) ?? []),
           let kab = RegionMatcher.match(city, in: (try? await PrayerAPI.cities(in: prov)) ?? []) {
            region = Region(provinsi: prov, kabkota: kab)
        }
        await refreshAdzan()
        return true
    }

    func choose(_ new: Region) async {
        region = new
        placeName = new.kabkota
        await refreshAdzan()
    }

    func setAdzan(_ on: Bool) async {
        guard on else { adzanOn = false; Adzan.cancel(); return }
        guard region != nil || coords != nil else { message = "Atur lokasi dulu supaya jadwal adzannya tepat."; return }
        guard await Adzan.requestPermission() else { message = "Izinkan notifikasi untuk Kala di Pengaturan iPhone."; return }
        adzanOn = true
        await refreshAdzan()
    }

    private func refreshAdzan() async {
        if adzanOn { await Adzan.reschedule(region: region, coords: coords, place: placeName) }
    }

    // MARK: Backup, same file format as the web app

    private struct Backup: Codable {
        struct Body: Codable {
            var dailyData: [String: DayData]?
            var quranProgress: QuranProgress?
            var quranBookmarks: [Bookmark]?
            var quranKhatam: [Khatam]?
        }
        var version = "1.0", appName = "Kala", exportDate = Khatam.iso(.now)
        var data: Body
    }

    func exportFile() -> URL? {
        let days = engine.dayKeys.reduce(into: [String: DayData]()) { $0[String($1.dropFirst(SyncEngine.dayPrefix.count))] = engine.load($1) }
        let backup = Backup(data: .init(dailyData: days, quranProgress: progress, quranBookmarks: bookmarks, quranKhatam: khatams))
        let url = URL.temporaryDirectory.appending(path: "kala-backup-\(Day.key(.now)).json")
        do { try JSONEncoder().encode(backup).write(to: url); return url } catch { return nil }
    }

    func importFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let raw = try? Data(contentsOf: url), let backup = try? JSONDecoder().decode(Backup.self, from: raw), backup.appName == "Kala" else {
            message = "Format file tidak valid"
            return
        }
        for (date, value) in backup.data.dailyData ?? [:] where SyncEngine.isSyncKey(SyncEngine.dayPrefix + date) { save(SyncEngine.dayPrefix + date, value) }
        if let p = backup.data.quranProgress { progress = p }
        if let b = backup.data.quranBookmarks { bookmarks = b }
        if let k = backup.data.quranKhatam { khatams = k }
        message = "Data berhasil diimpor"
    }
}
