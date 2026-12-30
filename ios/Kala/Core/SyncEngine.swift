import Foundation

/// The cloud side, reduced to what sync needs. Keys are the local storage keys; values are JSON.
protocol CloudStore: Sendable {
    func pull(user: String) async throws -> [String: Data]
    func push(_ values: [String: Data], user: String) async throws
}

/// Local data is the working copy; Supabase is a per-user copy of it (same rules as the web app's cloud-sync.ts).
/// Every edit marks its key as pending until the cloud has it, so offline edits are sent later
/// and are never overwritten by older cloud data.
final class SyncEngine {
    static let dayPrefix = "kala_data_"
    static let userKeys: Set<String> = ["kala_quran_progress", "kala_quran_bookmarks", "kala_quran_khatam"]
    private static let cooldown: TimeInterval = 5 * 60

    private let store: UserDefaults
    private let cloud: CloudStore
    private var last: Task<Void, Error>?
    var activeUser: String?
    /// Called when a sync brought in changes.
    var onChange: () -> Void = {}
    var onPushError: (Error) -> Void = { print("[Kala Sync] push failed, will retry:", $0) }

    init(store: UserDefaults, cloud: CloudStore) {
        self.store = store
        self.cloud = cloud
    }

    // MARK: Local data

    func load<T: Decodable>(_ key: String) -> T? {
        data(key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    func save(_ key: String, _ value: some Encodable) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let json = try? encoder.encode(value) else { return }
        store.set(json, forKey: key)
        guard Self.isSyncKey(key) else { return }
        pending.insert(key)
        if let user = activeUser {
            let job = enqueue { try await self.pushPending(user) }
            Task { do { try await job.value } catch { onPushError(error) } }
        }
    }

    var dayKeys: [String] { localKeys.filter { $0.hasPrefix(Self.dayPrefix) } }

    static func isSyncKey(_ key: String) -> Bool {
        if userKeys.contains(key) { return true }
        guard key.hasPrefix(dayPrefix) else { return false }
        let day = String(key.dropFirst(dayPrefix.count))
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = Day.cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return false }
        return Day.key(date) == day // rejects impossible dates such as 2026-02-31
    }

    // MARK: Sync

    func isDue(_ user: String) -> Bool {
        owner != user || !pending.isEmpty || Date.now.timeIntervalSince1970 - store.double(forKey: "kala_last_sync") > Self.cooldown
    }

    /// Push pending edits, then pull. Throws if the cloud can't be reached; nothing is lost.
    func sync(_ user: String) async throws {
        try await enqueue { try await self.run(user) }.value
    }

    /// Forget everything tied to an account, after it has been deleted.
    func reset() {
        localKeys.forEach(store.removeObject)
        pending = []
        owner = nil
        onChange()
    }

    // One job at a time, so an older write can't land after a newer one.
    private func enqueue(_ job: @escaping () async throws -> Void) -> Task<Void, Error> {
        let previous = last
        let task = Task { _ = await previous?.result; try await job() }
        last = task
        return task
    }

    private func pushPending(_ user: String) async throws {
        // Data not yet claimed by this user is handled by the first full sync.
        guard owner == user, !pending.isEmpty else { return }
        let sent = pending.reduce(into: [String: Data]()) { $0[$1] = data($1) }
        let gone = pending.subtracting(sent.keys)
        if !sent.isEmpty { try await cloud.push(sent, user: user) }
        // Keys edited again while the request was running stay pending.
        pending = pending.subtracting(gone).filter { sent[$0] == nil || data($0) != sent[$0] }
    }

    private func run(_ user: String) async throws {
        let firstSync = owner != user
        var changed = false
        if firstSync {
            if owner != nil { // another account's data must not end up in this one
                localKeys.forEach(store.removeObject)
                owner = nil
                changed = true
            }
            pending = []
        } else {
            try await pushPending(user)
        }

        let remote = try await cloud.pull(user: user)
        for (key, value) in remote where !pending.contains(key) && !Self.sameJSON(value, data(key)) {
            store.set(value, forKey: key)
            changed = true
        }
        if firstSync {
            // Guest data joins the account: the cloud wins where both exist, the rest is uploaded.
            pending.formUnion(localKeys.filter { remote[$0] == nil })
            owner = user
        }
        if changed { onChange() }
        if firstSync { try await pushPending(user) }
        store.set(Date.now.timeIntervalSince1970, forKey: "kala_last_sync")
    }

    // MARK: Storage

    private func data(_ key: String) -> Data? { store.data(forKey: key) }
    private var localKeys: [String] { store.dictionaryRepresentation().keys.filter(Self.isSyncKey) }
    private var owner: String? {
        get { store.string(forKey: "kala_sync_owner") }
        set { store.set(newValue, forKey: "kala_sync_owner") }
    }
    private var pending: Set<String> {
        get { Set(store.stringArray(forKey: "kala_sync_pending") ?? []) }
        set { store.set(Array(newValue), forKey: "kala_sync_pending") }
    }

    private static func sameJSON(_ a: Data, _ b: Data?) -> Bool {
        guard let b else { return false }
        if a == b { return true }
        let x = try? JSONSerialization.jsonObject(with: a, options: .fragmentsAllowed) as? NSObject
        let y = try? JSONSerialization.jsonObject(with: b, options: .fragmentsAllowed) as? NSObject
        return x != nil && x == y
    }
}
