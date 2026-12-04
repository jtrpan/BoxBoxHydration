import Foundation

// MARK: - Pure mutations

extension Ledger {
    public static let lapRange = 10...1500

    /// Log a lap. Idempotent on `id`: a deterministic id (e.g. derived from a notification action)
    /// logged twice — by the phone and the watch — lands once.
    @discardableResult
    public mutating func log(ml: Int, tyre: Tyre, source: Source, at date: Date, tz: TimeZone = .current, id: UUID = UUID()) -> Drink {
        if let existing = drinks.first(where: { $0.id == id }) { return existing }
        let amount = min(max(ml, Ledger.lapRange.lowerBound), Ledger.lapRange.upperBound)
        let pit = PitStop.evaluate(at: date, calls: callsFired(by: date), drinks: drinks)
        let d = Drink(id: id, ml: amount, date: date, timeZone: tz, tyre: tyre, source: source, modified: date, pitStop: pit)
        drinks.append(d)
        return d
    }

    /// Tombstone a lap (kept so the deletion syncs; pruned after 30 days).
    public mutating func delete(_ id: UUID, now: Date) {
        guard let i = drinks.firstIndex(where: { $0.id == id }) else { return }
        drinks[i].deleted = true
        drinks[i].modified = max(now, drinks[i].modified.addingTimeInterval(0.001))
    }

    public mutating func edit(_ id: UUID, ml: Int? = nil, date: Date? = nil, now: Date) {
        guard let i = drinks.firstIndex(where: { $0.id == id }) else { return }
        if let ml {
            drinks[i].ml = min(max(ml, Ledger.lapRange.lowerBound), Ledger.lapRange.upperBound)
            drinks[i].tyre = settings.tyres.compound(for: drinks[i].ml)
        }
        if let date { drinks[i].date = date }
        drinks[i].modified = max(now, drinks[i].modified.addingTimeInterval(0.001))
    }

    /// Drop tombstones and fired calls nobody can still need.
    public mutating func prune(now: Date) {
        drinks.removeAll { $0.deleted && now.timeIntervalSince($0.modified) > 30 * 86400 }
        firedCalls.removeAll { now.timeIntervalSince($0) > 3 * 86400 }
        workouts.removeAll { now.timeIntervalSince($0.end) > 120 * 86400 }
    }
}

// MARK: - Sync

/// What one device tells the other. Everything in it merges idempotently.
public struct SyncPayload: Codable, Sendable {
    public var drinks: [Drink] = []
    public var workouts: [Workout] = []
    public var days: [String: DayPlan] = [:]
    public var settings: Settings?
    public var plannedCalls: [PlannedCall]?
    public var planModified: Date?
    public var firedCalls: [Date] = []
    public var snoozeUntil: Date?
    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        drinks = c[.drinks, []]
        workouts = c[.workouts, []]
        days = c[.days, [:]]
        settings = c[.settings, nil]
        plannedCalls = c[.plannedCalls, nil]
        planModified = c[.planModified, nil]
        firedCalls = c[.firedCalls, []]
        snoozeUntil = c[.snoozeUntil, nil]
    }

    public func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }
    public static func decode(_ data: Data) -> SyncPayload? { try? JSONDecoder().decode(SyncPayload.self, from: data) }
}

extension Ledger {
    /// Recent state (drinks/workouts touched in the last `days` days) for an anti-entropy snapshot.
    public func payload(now: Date, days n: Int = 3, includeSettings: Bool = true) -> SyncPayload {
        let cutoff = now.addingTimeInterval(-Double(n) * 86400)
        var p = SyncPayload()
        p.drinks = drinks.filter { $0.modified >= cutoff || $0.date >= cutoff }
        p.workouts = workouts.filter { $0.end >= cutoff }
        p.days = self.days.filter { $0.value.modified >= cutoff }
        p.firedCalls = firedCalls
        p.snoozeUntil = snoozeUntil
        if includeSettings {
            p.settings = settings
            p.plannedCalls = plannedCalls
            p.planModified = planModified
        }
        return p
    }

    /// Merge a payload. Drinks: per-UUID last-writer-wins on `modified` (tombstone wins a tie).
    /// Commutative and idempotent, so duplicate or out-of-order deliveries are harmless.
    /// Returns whether anything changed.
    @discardableResult
    public mutating func merge(_ p: SyncPayload) -> Bool {
        var changed = false
        var index = Dictionary(drinks.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        for incoming in p.drinks {
            if let i = index[incoming.id] {
                let mine = drinks[i]
                if incoming.modified > mine.modified || (incoming.modified == mine.modified && incoming.deleted && !mine.deleted) {
                    drinks[i] = incoming
                    changed = true
                }
            } else {
                index[incoming.id] = drinks.count
                drinks.append(incoming)
                changed = true
            }
        }
        for w in p.workouts where !workouts.contains(where: { $0.id == w.id }) {
            workouts.append(w)
            changed = true
        }
        for (k, plan) in p.days where (days[k]?.modified ?? .distantPast) < plan.modified {
            days[k] = plan
            changed = true
        }
        if let s = p.settings, s.modified > settings.modified {
            settings = s
            changed = true
        }
        if let calls = p.plannedCalls, let m = p.planModified, m > planModified {
            plannedCalls = calls
            planModified = m
            changed = true
        }
        if let s = p.snoozeUntil, s > (snoozeUntil ?? .distantPast) {
            snoozeUntil = s
            changed = true
        }
        let fired = Set(firedCalls).union(p.firedCalls)
        if fired.count != firedCalls.count {
            firedCalls = fired.sorted()
            changed = true
        }
        return changed
    }
}

// MARK: - File store

/// The ledger on disk, shared between processes (app, widget extension, intents) through an App Group.
/// Every read-modify-write is wrapped in `NSFileCoordinator`, so concurrent writers serialise
/// instead of clobbering each other, and other processes are pinged via a Darwin notification.
public final class LedgerStore: Sendable {
    public static let changedNotification = "app.boxbox.ledger.changed"
    public let url: URL
    /// False when the App Group isn't provisioned and we fell back to the app's private container.
    public let isInAppGroup: Bool

    public init(url: URL, isInAppGroup: Bool = true) {
        self.url = url
        self.isInAppGroup = isInAppGroup
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    /// The App Group container if it's provisioned, otherwise the app's own Application Support
    /// (free-team fallback: the app keeps working, widgets just can't see the data).
    public static func shared(appGroup: String) -> LedgerStore {
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return LedgerStore(url: group.appendingPathComponent("ledger.json"))
        }
        let local = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LedgerStore(url: local.appendingPathComponent("ledger.json"), isInAppGroup: false)
    }

    public func read() -> Ledger {
        var ledger = Ledger()
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { u in
            ledger = Self.load(u)
        }
        return ledger
    }

    @discardableResult
    public func update<T>(_ body: (inout Ledger) -> T) -> T {
        var result: T?
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMerging, error: &error) { u in
            var ledger = Self.load(u)
            result = body(&ledger)
            Self.save(ledger, to: u)
        }
        if result == nil {
            // Coordination failed (shouldn't happen): still apply, uncoordinated, rather than lose the write.
            var ledger = Self.load(url)
            result = body(&ledger)
            Self.save(ledger, to: url)
        }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(Self.changedNotification as CFString), nil, nil, true)
        return result!
    }

    static func load(_ u: URL) -> Ledger {
        guard let data = try? Data(contentsOf: u), !data.isEmpty else { return Ledger() }
        do {
            return try JSONDecoder().decode(Ledger.self, from: data)
        } catch {
            // Never silently drop history: park the unreadable file next to the new one.
            let backup = u.deletingLastPathComponent()
                .appendingPathComponent("ledger-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: u, to: backup)
            return Ledger()
        }
    }

    static func save(_ ledger: Ledger, to u: URL) {
        guard let data = try? JSONEncoder().encode(ledger) else { return }
        #if os(iOS) || os(watchOS)
        // Readable after first unlock so notification actions on a locked phone can still log.
        try? data.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: u, options: .atomic)
        #endif
    }
}

/// Calls `handler` (on the main queue) whenever any process writes the ledger.
public final class LedgerObserver: @unchecked Sendable {
    private let handler: () -> Void

    public init(_ handler: @escaping () -> Void) {
        self.handler = handler
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let me = Unmanaged<LedgerObserver>.fromOpaque(observer).takeUnretainedValue()
                DispatchQueue.main.async { me.handler() }
            },
            LedgerStore.changedNotification as CFString, nil, .deliverImmediately)
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }
}

// MARK: - CSV export

public enum CSV {
    public static func laps(_ ledger: Ledger) -> String {
        let clock = ledger.settings.clock
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        var out = "race_day,logged_at,time_zone,ml,tyre,source,pit_stop_s\n"
        for d in ledger.liveDrinks.sorted(by: { $0.date < $1.date }) {
            iso.timeZone = d.timeZone
            let pit = d.pitStop.map { String(format: "%.1f", $0) } ?? ""
            out += "\(clock.dayKey(for: d)),\(iso.string(from: d.date)),\(d.timeZoneID),\(d.ml),\(d.tyre.rawValue),\(d.source.rawValue),\(pit)\n"
        }
        return out
    }
}
