import Foundation

/// Timing-screen sector colours.
public enum Flag: String, Codable, Sendable, CaseIterable {
    case purple, green, yellow

    public var label: String {
        switch self {
        case .purple: "Purple"
        case .green: "Green"
        case .yellow: "Yellow"
        }
    }
}

public enum SectorState: Hashable, Sendable {
    case upcoming
    case live(Flag)
    case done(Flag)

    public var flag: Flag? {
        switch self {
        case .upcoming: nil
        case .live(let f), .done(let f): f
        }
    }
}

/// Safety Car catch-up: small, spaced sips, capped well under 1 L/h. Whatever doesn't fit
/// before bedtime is deliberately left on the table.
public struct CatchUpPlan: Hashable, Sendable {
    public let sipMl: Int
    public let everyMinutes: Int
    public let projectedMl: Int
    public let shortfallMl: Int
}

public struct RaceSnapshot: Sendable {
    public enum Phase: Sendable { case formation, racing, finished }

    public let day: DayKey
    public let now: Date
    public let curve: PaceCurve
    public let targetMl: Int
    public let intakeMl: Int
    public let expectedMl: Int
    /// Today's live drinks, oldest first.
    public let laps: [Drink]
    public let sectors: [SectorState]
    public let nextCall: PlannedCall?
    public let catchUp: CatchUpPlan?
    public let wet: Bool

    public var deltaMl: Int { intakeMl - expectedMl }
    public var progress: Double { Double(intakeMl) / Double(max(targetMl, 1)) }
    public var paceProgress: Double { Double(expectedMl) / Double(max(targetMl, 1)) }
    public var flag: Flag { Race.flag(deltaMl: Double(deltaMl), targetMl: Double(targetMl)) }
    public var safetyCar: Bool { phase == .racing && Race.isSafetyCar(deltaMl: Double(deltaMl), targetMl: Double(targetMl)) }
    public var chequered: Bool { intakeMl >= targetMl }
    public var currentSector: Int? { curve.sector(at: now) }
    public var lastLap: Drink? { laps.last }
    public var phase: Phase { now < curve.start ? .formation : (now >= curve.end ? .finished : .racing) }
    public var remainingMl: Int { max(0, targetMl - intakeMl) }
}

public enum Race {
    /// Delta thresholds as a fraction of the day's target.
    public static let purpleAhead = 0.05
    public static let greenBand = 0.08
    public static let safetyCarBehind = 0.25
    /// Catch-up planning rate. The hard rail is "never encourage more than ~1 L/h"; we plan at 750.
    public static let safeRateMlPerHour = 750.0

    public static func flag(deltaMl: Double, targetMl: Double) -> Flag {
        let t = max(targetMl, 1)
        if deltaMl >= purpleAhead * t { return .purple }
        if deltaMl >= -greenBand * t { return .green }
        return .yellow
    }

    public static func isSafetyCar(deltaMl: Double, targetMl: Double) -> Bool {
        deltaMl <= -safetyCarBehind * max(targetMl, 1)
    }

    public static func intake(_ drinks: [Drink], upTo t: Date) -> Int {
        drinks.reduce(0) { $0 + ($1.date <= t ? $1.ml : 0) }
    }

    public static func catchUp(intakeMl: Int, targetMl: Int, now: Date, windowEnd: Date) -> CatchUpPlan? {
        let remaining = targetMl - intakeMl
        let hoursLeft = windowEnd.timeIntervalSince(now) / 3600
        guard remaining > 0, hoursLeft > 0.1 else { return nil }
        let every = 20
        let stops = max(1, Int(hoursLeft * 60 / Double(every)))
        let achievable = min(Double(remaining), safeRateMlPerHour * hoursLeft)
        let sip = min(250, max(100, Int((achievable / Double(stops) / 50).rounded(.up)) * 50))
        let projected = intakeMl + min(remaining, sip * stops)
        return CatchUpPlan(sipMl: sip, everyMinutes: every, projectedMl: projected, shortfallMl: max(0, targetMl - projected))
    }

    /// Live drinks belonging to `day` (each evaluated in its own logged time zone).
    public static func drinks(of day: DayKey, in ledger: Ledger) -> [Drink] {
        let clock = ledger.settings.clock
        return ledger.liveDrinks.filter { clock.dayKey(for: $0) == day }.sorted { $0.date < $1.date }
    }

    public static func curve(for plan: DayPlan, day: DayKey, clock: DayClock) -> PaceCurve {
        PaceCurve(window: clock.window(of: day, startMin: plan.windowStartMin, endMin: plan.windowEndMin, in: plan.timeZone),
                  targetMl: plan.targetMl)
    }

    public static func snapshot(_ ledger: Ledger, now: Date, tz: TimeZone = .current) -> RaceSnapshot {
        let clock = ledger.settings.clock
        let day = clock.dayKey(for: now, in: tz)
        let plan = ledger.plan(for: day, tz: tz, now: now)
        let curve = curve(for: plan, day: day, clock: clock)
        let laps = drinks(of: day, in: ledger)
        let intake = laps.reduce(0) { $0 + $1.ml }
        let expected = Int(curve.expected(at: now).rounded())
        let target = Double(plan.targetMl)

        let sectors: [SectorState] = curve.sectors.map { s in
            if now < s.lowerBound { return .upcoming }
            if now < s.upperBound {
                return .live(flag(deltaMl: Double(Race.intake(laps, upTo: now)) - curve.expected(at: now), targetMl: target))
            }
            return .done(flag(deltaMl: Double(Race.intake(laps, upTo: s.upperBound)) - curve.expected(at: s.upperBound), targetMl: target))
        }

        let next = ledger.plannedCalls.filter { $0.date > now }.min { $0.date < $1.date }
        var catchUp: CatchUpPlan?
        if now >= curve.start, now < curve.end, isSafetyCar(deltaMl: Double(intake - expected), targetMl: target) {
            catchUp = Race.catchUp(intakeMl: intake, targetMl: plan.targetMl, now: now, windowEnd: curve.end)
        }
        return RaceSnapshot(day: day, now: now, curve: curve, targetMl: plan.targetMl, intakeMl: intake,
                            expectedMl: expected, laps: laps, sectors: sectors, nextCall: next,
                            catchUp: catchUp, wet: plan.wet)
    }
}

extension Ledger {
    public func workouts(on day: DayKey, tz: TimeZone) -> [Workout] {
        let b = settings.clock.bounds(of: day, in: tz)
        return workouts.filter { b.contains($0.end) }
    }

    public func breakdown(for day: DayKey, tz: TimeZone) -> TargetBreakdown {
        TargetEngine.compute(settings: settings, workouts: workouts(on: day, tz: tz), maxTempC: heat[day.description])
    }

    /// Stored regulations for `day`, or ones derived from current settings if the day was never planned.
    public func plan(for day: DayKey, tz: TimeZone, now: Date) -> DayPlan {
        if let p = days[day.description] { return p }
        let b = breakdown(for: day, tz: tz)
        return DayPlan(targetMl: b.totalMl, windowStartMin: settings.windowStartMin, windowEndMin: settings.windowEndMin,
                       timeZoneID: tz.identifier, wet: b.wet, modified: now)
    }

    /// Snapshot today's regulations from current settings + workouts. Call after any settings/workout change.
    @discardableResult
    public mutating func refreshPlan(now: Date, tz: TimeZone) -> TargetBreakdown {
        let day = settings.clock.dayKey(for: now, in: tz)
        let b = breakdown(for: day, tz: tz)
        let fresh = DayPlan(targetMl: b.totalMl, windowStartMin: settings.windowStartMin, windowEndMin: settings.windowEndMin,
                            timeZoneID: tz.identifier, wet: b.wet, modified: now)
        let old = days[day.description]
        if old == nil || old!.targetMl != fresh.targetMl || old!.windowStartMin != fresh.windowStartMin
            || old!.windowEndMin != fresh.windowEndMin || old!.timeZoneID != fresh.timeZoneID || old!.wet != fresh.wet {
            days[day.description] = fresh
        }
        return b
    }
}
