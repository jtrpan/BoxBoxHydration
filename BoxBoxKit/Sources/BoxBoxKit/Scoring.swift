import Foundation

/// One day's classified result.
public struct RaceResult: Codable, Hashable, Sendable, Identifiable {
    public var day: DayKey
    public var targetMl: Int
    public var intakeMl: Int
    /// nil = DNF (finished under 90 % of race distance; the real-world classification rule).
    public var position: Int?
    public var points: Int
    public var sectors: [Flag]
    public var chequered: Bool
    public var safetyCar: Bool
    public var wet: Bool
    /// Mean normalised distance from the pace curve across the window (0 = perfect).
    public var trackingError: Double
    public var fastestPitStop: Double?
    public var laps: Int

    public var id: DayKey { day }
    public var classified: Bool { position != nil }
    public var purpleSectors: Int { sectors.filter { $0 == .purple }.count }
    public var podium: Bool { (position ?? 99) <= 3 }
}

public enum Scoring {
    /// Real-world points for P1–P10.
    public static let pointsTable = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
    public static let classifiedFraction = 0.9
    public static let purpleBonus = 1
    public static let wetBonus = 2
    /// Upper error bound for P1…P10; beyond that each extra 0.06 drops a place, down to P20.
    public static let thresholds: [Double] = [0.04, 0.07, 0.10, 0.14, 0.18, 0.23, 0.28, 0.34, 0.40, 0.47]
    /// Sample spacing for the tracking error.
    public static let sampleStep: TimeInterval = 10 * 60

    public static func position(error: Double) -> Int {
        if let i = thresholds.firstIndex(where: { error < $0 }) { return i + 1 }
        return min(20, 11 + Int((error - thresholds.last!) / 0.06))
    }

    /// Provisional position mid-race: how well you've tracked the curve so far (ignores classification).
    public static func livePosition(_ snap: RaceSnapshot) -> Int? {
        guard snap.now > snap.curve.start else { return nil }
        return position(error: trackingError(snap.laps, curve: snap.curve, until: snap.now).error)
    }

    public static func points(position: Int?) -> Int {
        guard let p = position, p >= 1, p <= pointsTable.count else { return 0 }
        return pointsTable[p - 1]
    }

    /// How far, on average, the day strayed from the pace curve, as a fraction of target.
    /// Being behind costs fully; being more than 15 % ahead costs half (front-loading 2 L at 7 am isn't the goal either).
    /// Also reports whether the Safety Car was ever out.
    public static func trackingError(_ drinks: [Drink], curve: PaceCurve, until: Date? = nil) -> (error: Double, safetyCar: Bool) {
        let stop = min(until ?? curve.end, curve.end)
        let T = max(curve.targetMl, 1)
        let sorted = drinks.sorted { $0.date < $1.date }
        var t = curve.start
        var total = 0.0, n = 0
        var safetyCar = false
        var idx = 0, intake = 0.0
        while t <= stop {
            while idx < sorted.count, sorted[idx].date <= t { intake += Double(sorted[idx].ml); idx += 1 }
            let delta = intake - curve.expected(at: t)
            total += max(0, -delta) / T + 0.5 * max(0, delta - 0.15 * T) / T
            if Race.isSafetyCar(deltaMl: delta, targetMl: T) { safetyCar = true }
            n += 1
            t = t.addingTimeInterval(sampleStep)
        }
        return (n > 0 ? total / Double(n) : 0, safetyCar)
    }

    public static func result(day: DayKey, plan: DayPlan, drinks: [Drink], clock: DayClock) -> RaceResult {
        let curve = Race.curve(for: plan, day: day, clock: clock)
        let intake = drinks.reduce(0) { $0 + $1.ml }
        let (error, sc) = trackingError(drinks, curve: curve)
        let classified = Double(intake) >= classifiedFraction * Double(plan.targetMl)
        let chequered = intake >= plan.targetMl
        let pos = classified ? position(error: error) : nil
        let sectors = curve.sectors.map { s in
            Race.flag(deltaMl: Double(Race.intake(drinks, upTo: s.upperBound)) - curve.expected(at: s.upperBound),
                      targetMl: Double(plan.targetMl))
        }
        var pts = points(position: pos)
        if pos != nil {
            pts += sectors.filter { $0 == .purple }.count * purpleBonus
            if plan.wet && chequered { pts += wetBonus }
        }
        return RaceResult(day: day, targetMl: plan.targetMl, intakeMl: intake, position: pos, points: pts,
                          sectors: sectors, chequered: chequered, safetyCar: sc, wet: plan.wet,
                          trackingError: error, fastestPitStop: drinks.compactMap(\.pitStop).min(), laps: drinks.count)
    }

    /// Results for every completed day (strictly before `today`) that had a plan or any drinks.
    public static func results(_ ledger: Ledger, today: DayKey, tz: TimeZone) -> [RaceResult] {
        let clock = ledger.settings.clock
        var byDay: [DayKey: [Drink]] = [:]
        for d in ledger.liveDrinks { byDay[clock.dayKey(for: d), default: []].append(d) }
        var keys = Set(byDay.keys)
        for k in ledger.days.keys { if let d = DayKey(k) { keys.insert(d) } }
        return keys.filter { $0 < today }.sorted().map { day in
            let plan = ledger.days[day.description] ?? ledger.plan(for: day, tz: tz, now: Date())
            return result(day: day, plan: plan, drinks: byDay[day] ?? [], clock: clock)
        }
    }
}

// MARK: - Pit stops

public enum PitStop {
    /// Logging within this long after a pit call earns a pit-stop time.
    public static let window: TimeInterval = 15 * 60
    public static let legendary = 2.0
    /// Real response time (s) → fun pit-stop time (s). Under ~25 s of reaction is a sub-2 "legendary" stop.
    static let table: [(TimeInterval, Double)] = [(0, 1.80), (30, 2.02), (60, 2.15), (120, 2.40), (300, 3.00), (600, 4.20), (900, 6.00)]

    public static func time(response: TimeInterval) -> Double? {
        guard response >= 0, response <= window else { return nil }
        for i in 1..<table.count where response <= table[i].0 {
            let (x0, y0) = table[i - 1], (x1, y1) = table[i]
            let v = y0 + (y1 - y0) * (response - x0) / (x1 - x0)
            return (v * 10).rounded() / 10
        }
        return table.last!.1
    }

    /// Pit-stop time for a lap logged at `t`: the most recent call fired ≤ 15 min earlier, provided
    /// no other lap already answered it.
    public static func evaluate(at t: Date, calls: [Date], drinks: [Drink]) -> Double? {
        guard let call = calls.filter({ $0 <= t && t.timeIntervalSince($0) <= window }).max() else { return nil }
        let answered = drinks.contains { !$0.deleted && $0.date >= call && $0.date < t }
        return answered ? nil : time(response: t.timeIntervalSince(call))
    }
}

// MARK: - Seasons

public struct Season: Identifiable, Hashable, Sendable {
    public let year: Int
    public let month: Int
    public let results: [RaceResult]

    public var id: String { String(format: "%04d-%02d", year, month) }
    public var name: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        return "\(f.monthSymbols[month - 1]) \(year)"
    }
    public var points: Int { results.reduce(0) { $0 + $1.points } }
    public var wins: Int { results.filter { $0.position == 1 }.count }
    public var podiums: Int { results.filter(\.podium).count }
    public var dnfs: Int { results.filter { !$0.classified }.count }
    public var chequeredFlags: Int { results.filter(\.chequered).count }
    public var fastestPitStop: Double? { results.compactMap(\.fastestPitStop).min() }
    /// Cumulative points after each round (day of month) — the "ghost car" line.
    public var cumulative: [(round: Int, points: Int)] {
        var total = 0
        return results.sorted { $0.day < $1.day }.map { r in
            total += r.points
            return (r.day.day, total)
        }
    }
    public func points(throughRound round: Int) -> Int {
        results.filter { $0.day.day <= round }.reduce(0) { $0 + $1.points }
    }
}

public enum Seasons {
    /// Calendar-month seasons, oldest first.
    public static func group(_ results: [RaceResult]) -> [Season] {
        Dictionary(grouping: results) { $0.day.year * 100 + $0.day.month }
            .sorted { $0.key < $1.key }
            .map { Season(year: $0.key / 100, month: $0.key % 100, results: $0.value.sorted { $0.day < $1.day }) }
    }
}

// MARK: - Streaks

public struct StreakInfo: Hashable, Sendable {
    public var current: Int
    public var best: Int
    /// Days saved by a weekly "tyre allocation" freeze within the current streak.
    public var frozen: [DayKey]
    /// Is this week's freeze still available?
    public var freezeAvailable: Bool

    public init(current: Int, best: Int, frozen: [DayKey], freezeAvailable: Bool) {
        self.current = current
        self.best = best
        self.frozen = frozen
        self.freezeAvailable = freezeAvailable
    }
}

public enum Streaks {
    /// Consecutive chequered flags. One freeze per ISO week covers one missed day.
    /// Today only counts once it's chequered; an unfinished today never breaks the streak.
    public static func compute(chequered: Set<DayKey>, firstDay: DayKey?, today: DayKey, todayChequered: Bool) -> StreakInfo {
        let thisWeek = today.isoWeek
        guard let first = firstDay else {
            return StreakInfo(current: todayChequered ? 1 : 0, best: todayChequered ? 1 : 0, frozen: [], freezeAvailable: true)
        }
        var flags = chequered
        if todayChequered { flags.insert(today) }

        // Current streak, walking backwards.
        var count = 0
        var usedWeeks = Set<Int>()
        var frozen: [DayKey] = []
        var earliestFlag: DayKey?
        var d = todayChequered ? today : today.adding(days: -1)
        while d >= first {
            if flags.contains(d) {
                count += 1
                earliestFlag = d
            } else if !usedWeeks.contains(d.isoWeek) {
                usedWeeks.insert(d.isoWeek)
                frozen.append(d)
            } else {
                break
            }
            d = d.adding(days: -1)
        }
        // A freeze only counts if it bridged something: drop ones older than the earliest counted flag.
        frozen = frozen.filter { f in earliestFlag.map { f > $0 } ?? false }
        usedWeeks = Set(frozen.map(\.isoWeek))

        // Best streak, walking forwards.
        var best = 0, run = 0
        var runWeeks = Set<Int>()
        var day = first
        while day <= today {
            if flags.contains(day) {
                run += 1
            } else if day == today {
                // unfinished today: neither extends nor breaks
            } else if run > 0, !runWeeks.contains(day.isoWeek) {
                runWeeks.insert(day.isoWeek)
            } else {
                run = 0
                runWeeks = []
            }
            best = max(best, run)
            day = day.adding(days: 1)
        }
        return StreakInfo(current: count, best: max(best, count), frozen: frozen,
                          freezeAvailable: !usedWeeks.contains(thisWeek))
    }
}
