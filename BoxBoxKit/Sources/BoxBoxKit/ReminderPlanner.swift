import Foundation

/// One scheduled "Box, box" pit call. Content is rendered from `cue` by `RaceEngineer`.
public struct PlannedCall: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var date: Date
    public var cue: RadioCue
    /// Projected delta at fire time if nothing else gets logged.
    public var deltaMl: Int
    public var tyre: Tyre
    public var ml: Int
    public var sector: Int
    public var day: DayKey
    public var index: Int
    /// Wall-clock "HH:mm" of the last lap when the call was planned (for "not since 10:30" lines).
    public var since: String?

    public init(id: String, date: Date, cue: RadioCue, deltaMl: Int, tyre: Tyre, ml: Int, sector: Int,
                day: DayKey, index: Int, since: String? = nil) {
        self.id = id
        self.date = date
        self.cue = cue
        self.deltaMl = deltaMl
        self.tyre = tyre
        self.ml = ml
        self.sector = sector
        self.day = day
        self.index = index
        self.since = since
    }
}

/// Plans the day's pit calls from the pace delta. Pure: the same inputs always give the same schedule.
///
/// Rule: after the last pit event (a lap or a fired call), the next call is the first instant `s`
/// at least `minInterval` later where `s − anchor ≥ interval(delta(s))` and you're not comfortably
/// ahead. `interval` slides from `maxInterval` (on pace) to `minInterval` (≥ 15 % of target behind).
/// The simulation assumes nothing else gets logged, so an ignored schedule gets denser. The moment
/// anything is logged on any surface, the whole schedule is replanned.
public enum ReminderPlanner {
    public static let maxCallsPerDay = 16
    public static let daysAhead = 2
    public static let step: TimeInterval = 5 * 60
    public static let lastCallBuffer: TimeInterval = 20 * 60
    public static let firstCallDelay: TimeInterval = 30 * 60
    public static let longGap: TimeInterval = 3 * 3600
    /// Delta (fraction of target) at which calls reach the minimum interval.
    public static let fullUrgency = 0.15

    public static func interval(deltaMl: Double, targetMl: Double, minI: TimeInterval, maxI: TimeInterval) -> TimeInterval {
        let behind = min(max(-deltaMl / (fullUrgency * max(targetMl, 1)), 0), 1)
        return maxI - (maxI - minI) * behind
    }

    public static func planDay(day: DayKey, curve: PaceCurve, intakeMl: Int, lastDrink: Date?, lastCall: Date?,
                               now: Date, settings: Settings, snoozeUntil: Date? = nil, tz: TimeZone) -> [PlannedCall] {
        guard settings.remindersOn, curve.targetMl > 0 else { return [] }
        let T = curve.targetMl
        let minI = Double(max(15, settings.minIntervalMin)) * 60
        let maxI = max(minI, Double(settings.maxIntervalMin) * 60)
        let lastAllowed = curve.end.addingTimeInterval(-lastCallBuffer)
        let earliest = max(now.addingTimeInterval(60), snoozeUntil ?? now)

        let inWindowLap = lastDrink.flatMap { $0 >= curve.start ? $0 : nil }
        var anchor = max(inWindowLap ?? curve.start, lastCall.flatMap { $0 >= curve.start ? $0 : nil } ?? curve.start)
        var calls: [PlannedCall] = []
        let hhmm: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_GB")
            f.timeZone = tz
            f.dateFormat = "HH:mm"
            return f
        }()

        while calls.count < maxCallsPerDay {
            var s: Date
            let lightsOut = calls.isEmpty && intakeMl == 0 && lastCall == nil
            if lightsOut {
                s = curve.start.addingTimeInterval(firstCallDelay)
            } else {
                s = anchor.addingTimeInterval(minI)
                while s <= lastAllowed {
                    let delta = Double(intakeMl) - curve.expected(at: s)
                    let quietAhead = delta >= Race.purpleAhead * T
                    if !quietAhead, s.timeIntervalSince(anchor) >= interval(deltaMl: delta, targetMl: T, minI: minI, maxI: maxI) { break }
                    s = s.addingTimeInterval(step)
                }
            }
            if s < earliest { s = earliest }
            guard s <= lastAllowed else { break }

            let delta = Int((Double(intakeMl) - curve.expected(at: s)).rounded())
            let cue: RadioCue
            if lightsOut {
                cue = .lightsOut
            } else if Race.isSafetyCar(deltaMl: Double(delta), targetMl: T) {
                cue = .safetyCar
            } else if let l = lastDrink, s.timeIntervalSince(l) >= longGap, calls.count % 2 == 0 {
                cue = .longGap
            } else if Race.flag(deltaMl: Double(delta), targetMl: T) == .yellow {
                cue = .behind
            } else {
                cue = .boxBox
            }
            let tyre: Tyre = (cue != .safetyCar && -delta >= 400) ? .medium : .soft
            calls.append(PlannedCall(
                id: "pit-\(day)-\(calls.count)", date: s, cue: cue, deltaMl: delta, tyre: tyre,
                ml: settings.tyres[tyre], sector: curve.sector(at: s) ?? 2, day: day, index: calls.count,
                since: lastDrink.map { hhmm.string(from: $0) }))
            anchor = s
        }
        return calls
    }

    /// Today's adaptive schedule plus a "nothing logged yet" schedule for the next `daysAhead` days,
    /// so reminders keep coming even if the app isn't opened. ≤ 48 requests, under iOS's 64 cap.
    public static func plan(ledger: Ledger, now: Date, tz: TimeZone) -> [PlannedCall] {
        let s = ledger.settings
        let clock = s.clock
        let today = clock.dayKey(for: now, in: tz)
        let snap = Race.snapshot(ledger, now: now, tz: tz)
        let lastFired = (ledger.firedCalls + ledger.plannedCalls.map(\.date).filter { $0 <= now })
            .filter { $0 >= snap.curve.start && $0 <= now }.max()
        var all = planDay(day: today, curve: snap.curve, intakeMl: snap.intakeMl, lastDrink: snap.lastLap?.date,
                          lastCall: lastFired, now: now, settings: s, snoozeUntil: ledger.snoozeUntil, tz: tz)
        let base = TargetEngine.compute(settings: s, workouts: []).totalMl
        for offset in 1...daysAhead {
            let day = today.adding(days: offset)
            let curve = PaceCurve(window: clock.window(of: day, startMin: s.windowStartMin, endMin: s.windowEndMin, in: tz), targetMl: base)
            all += planDay(day: day, curve: curve, intakeMl: 0, lastDrink: nil, lastCall: nil, now: now, settings: s, tz: tz)
        }
        return all
    }
}

extension Ledger {
    /// Install a new schedule. Calls from the old schedule that already fired move to `firedCalls`
    /// (pit-stop timing needs them); fired history older than 3 days is dropped.
    public mutating func applyPlan(_ calls: [PlannedCall], now: Date) {
        let fired = plannedCalls.map(\.date).filter { $0 <= now }
        firedCalls = Array(Set(firedCalls + fired)).filter { now.timeIntervalSince($0) < 3 * 86400 }.sorted()
        plannedCalls = calls
        planModified = now
        if let s = snoozeUntil, s <= now { snoozeUntil = nil }
    }

    /// All pit calls that have fired by `t` (from history and the current plan).
    public func callsFired(by t: Date) -> [Date] {
        (firedCalls + plannedCalls.map(\.date)).filter { $0 <= t }
    }
}
