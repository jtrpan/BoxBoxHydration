import Foundation

// MARK: - Tyres

/// Drink sizes, framed as tyre compounds. `inter` is the custom-amount compound.
public enum Tyre: String, Codable, CaseIterable, Sendable, Identifiable {
    case soft, medium, hard, inter

    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .soft: "Soft"
        case .medium: "Medium"
        case .hard: "Hard"
        case .inter: "Inter"
        }
    }
    public var letter: String {
        switch self {
        case .soft: "S"
        case .medium: "M"
        case .hard: "H"
        case .inter: "I"
        }
    }
    /// The three fixed-size compounds shown as buttons.
    public static let slicks: [Tyre] = [.soft, .medium, .hard]
}

public struct TyreSizes: Codable, Hashable, Sendable {
    public var soft = 250
    public var medium = 500
    public var hard = 750
    public init() {}

    public subscript(tyre: Tyre) -> Int {
        switch tyre {
        case .soft: soft
        case .medium: medium
        case .hard: hard
        case .inter: soft
        }
    }

    /// Which compound an arbitrary amount reads as (exact sizes map to their compound, anything else is an inter).
    public func compound(for ml: Int) -> Tyre {
        Tyre.slicks.first { self[$0] == ml } ?? .inter
    }
}

// MARK: - Drinks ("laps")

public enum Source: String, Codable, Sendable {
    case phone, watch, widget, notification, shortcut, control, demo
}

/// One logged drink. Value type with a last-writer-wins clock (`modified`) and a tombstone (`deleted`),
/// so two devices can merge without ever double counting (see README.md › Decisions D4).
public struct Drink: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var ml: Int
    public var date: Date
    /// Zone the drink was logged in: its day is evaluated in this zone so travel doesn't reshuffle history.
    public var timeZoneID: String
    public var tyre: Tyre
    public var source: Source
    public var modified: Date
    public var deleted: Bool
    /// Pit-stop time (seconds, fun-scaled) if this lap answered a pit call.
    public var pitStop: Double?

    public init(id: UUID = UUID(), ml: Int, date: Date, timeZone: TimeZone = .current, tyre: Tyre,
                source: Source, modified: Date? = nil, deleted: Bool = false, pitStop: Double? = nil) {
        self.id = id
        self.ml = ml
        self.date = date
        self.timeZoneID = timeZone.identifier
        self.tyre = tyre
        self.source = source
        self.modified = modified ?? date
        self.deleted = deleted
        self.pitStop = pitStop
    }

    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

// MARK: - Workouts

public struct Workout: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case swim, run, cycle, strength, hiit, walk, other

        public var label: String {
            switch self {
            case .swim: "swim"
            case .run: "run"
            case .cycle: "ride"
            case .strength: "lift"
            case .hiit: "HIIT"
            case .walk: "walk"
            case .other: "training"
            }
        }
        public var symbol: String {
            switch self {
            case .swim: "figure.pool.swim"
            case .run: "figure.run"
            case .cycle: "figure.outdoor.cycle"
            case .strength: "figure.strengthtraining.traditional"
            case .hiit: "figure.highintensity.intervaltraining"
            case .walk: "figure.walk"
            case .other: "figure.mixed.cardio"
            }
        }
    }

    public var id: UUID
    public var kind: Kind
    public var start: Date
    public var end: Date
    public var activeKcal: Double?
    public var distanceM: Double?

    public init(id: UUID = UUID(), kind: Kind, start: Date, end: Date, activeKcal: Double? = nil, distanceM: Double? = nil) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.activeKcal = activeKcal
        self.distanceM = distanceM
    }

    public var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

// MARK: - Settings

/// Everything the user can tune. Synced phone → watch as one last-writer-wins blob (`modified`).
public struct Settings: Codable, Hashable, Sendable {
    // Body + target
    public var weightKg: Double = 84
    public var heightCm: Double = 178
    public var mlPerKg: Double = 33
    public var trainingMlPerHour: Double = 500
    public var targetOverrideMl: Int?
    public var heatEnabled = false
    // Day shape (minutes after local midnight; end may be ≤ start to mean "after midnight")
    public var windowStartMin = 7 * 60
    public var windowEndMin = 22 * 60
    public var rolloverHour = 3
    // Reminders
    public var remindersOn = true
    public var minIntervalMin = 45
    public var maxIntervalMin = 120
    public var timeSensitive = false
    // Tyres + display
    public var tyres = TyreSizes()
    public var defaultTyre: Tyre = .soft
    public var imperial = false
    // Garage choices
    public var livery = "verde"
    public var helmet = "stripe"
    public var voice = "pitwall"
    public var icon = "default"
    // Extras
    public var liveActivity = false
    public var onboarded = false
    public var modified: Date = .distantPast

    public init() {}

    public var clock: DayClock { DayClock(rolloverHour: rolloverHour) }
    public var units: Units { imperial ? .imperial : .metric }

    /// Decoding is tolerant: a missing or malformed key falls back to its default, so adding a
    /// setting in a future build can never make the stored ledger unreadable.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        weightKg = c[.weightKg, d.weightKg]
        heightCm = c[.heightCm, d.heightCm]
        mlPerKg = c[.mlPerKg, d.mlPerKg]
        trainingMlPerHour = c[.trainingMlPerHour, d.trainingMlPerHour]
        targetOverrideMl = c[.targetOverrideMl, d.targetOverrideMl]
        heatEnabled = c[.heatEnabled, d.heatEnabled]
        windowStartMin = c[.windowStartMin, d.windowStartMin]
        windowEndMin = c[.windowEndMin, d.windowEndMin]
        rolloverHour = c[.rolloverHour, d.rolloverHour]
        remindersOn = c[.remindersOn, d.remindersOn]
        minIntervalMin = c[.minIntervalMin, d.minIntervalMin]
        maxIntervalMin = c[.maxIntervalMin, d.maxIntervalMin]
        timeSensitive = c[.timeSensitive, d.timeSensitive]
        tyres = c[.tyres, d.tyres]
        defaultTyre = c[.defaultTyre, d.defaultTyre]
        imperial = c[.imperial, d.imperial]
        livery = c[.livery, d.livery]
        helmet = c[.helmet, d.helmet]
        voice = c[.voice, d.voice]
        icon = c[.icon, d.icon]
        liveActivity = c[.liveActivity, d.liveActivity]
        onboarded = c[.onboarded, d.onboarded]
        modified = c[.modified, d.modified]
    }
}

// MARK: - Per-day regulations

/// The "race regulations" for one day, snapshotted while that day is live, so results can be
/// recomputed later from drinks alone without today's settings rewriting history (README.md › Decisions D8).
public struct DayPlan: Codable, Hashable, Sendable {
    public var targetMl: Int
    public var windowStartMin: Int
    public var windowEndMin: Int
    public var timeZoneID: String
    public var wet: Bool
    public var modified: Date

    public init(targetMl: Int, windowStartMin: Int, windowEndMin: Int, timeZoneID: String, wet: Bool, modified: Date) {
        self.targetMl = targetMl
        self.windowStartMin = windowStartMin
        self.windowEndMin = windowEndMin
        self.timeZoneID = timeZoneID
        self.wet = wet
        self.modified = modified
    }

    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

// MARK: - Ledger (the whole persisted state)

public struct Ledger: Codable, Sendable {
    /// All drinks including tombstones. Use `liveDrinks` for anything user-facing.
    public var drinks: [Drink] = []
    public var workouts: [Workout] = []
    /// DayKey string → regulations for that day.
    public var days: [String: DayPlan] = [:]
    public var settings = Settings()
    /// The current reminder schedule (phone-authoritative). Used for "next pit call" and pit-stop timing.
    public var plannedCalls: [PlannedCall] = []
    public var planModified: Date = .distantPast
    /// Pit calls that have already fired (kept a few days for pit-stop timing).
    public var firedCalls: [Date] = []
    public var snoozeUntil: Date?
    /// DayKey string → forecast max °C (only when the heat toggle is on).
    public var heat: [String: Double] = [:]
    /// Phone-local bookkeeping: drink UUID → HealthKit sync version written. Never synced.
    public var healthWritten: [String: Int] = [:]
    /// Phone-local: workouts we already sent a wet-race nudge for.
    public var nudgedWorkouts: [UUID] = []
    /// Achievements already celebrated (so the toast shows once).
    public var celebrated: [String] = []
    public var disclaimerSeen = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Ledger()
        drinks = c[.drinks, d.drinks]
        workouts = c[.workouts, d.workouts]
        days = c[.days, d.days]
        settings = c[.settings, d.settings]
        plannedCalls = c[.plannedCalls, d.plannedCalls]
        planModified = c[.planModified, d.planModified]
        firedCalls = c[.firedCalls, d.firedCalls]
        snoozeUntil = c[.snoozeUntil, d.snoozeUntil]
        heat = c[.heat, d.heat]
        healthWritten = c[.healthWritten, d.healthWritten]
        nudgedWorkouts = c[.nudgedWorkouts, d.nudgedWorkouts]
        celebrated = c[.celebrated, d.celebrated]
        disclaimerSeen = c[.disclaimerSeen, d.disclaimerSeen]
    }

    public var liveDrinks: [Drink] { drinks.filter { !$0.deleted } }
}

extension KeyedDecodingContainer {
    /// `c[.key, fallback]`: decode if present and valid, otherwise the fallback.
    subscript<T: Decodable>(key: Key, fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}
