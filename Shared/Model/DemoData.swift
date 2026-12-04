import Foundation
import BoxBoxKit

/// DEBUG-only seeded history (~6 weeks) for screenshots and manual testing (`-demo` launch argument).
enum DemoData {
    #if DEBUG
    /// Deterministic fake season(s): mostly tidy days, some sloppy ones, the odd evening chug and DNF,
    /// swims on Tuesdays and Fridays.
    static func seed(now: Date = Clock.now) {
        var rng = SplitMix(seed: 7)
        let tz = TimeZone.current
        var l = Ledger()
        l.settings.onboarded = true
        l.settings.modified = now
        l.disclaimerSeen = true
        let clock = l.settings.clock
        let today = clock.dayKey(for: now, in: tz)

        for back in stride(from: 45, through: 0, by: -1) {
            let day = today.adding(days: -back)
            let swim = day.weekday == 2 || day.weekday == 5
            var workouts: [Workout] = []
            if swim {
                let start = clock.date(day, minutes: 7 * 60 + 10, in: tz)
                workouts.append(Workout(id: rng.uuid(), kind: .swim, start: start, end: start.addingTimeInterval(45 * 60), activeKcal: 380 + Double(rng.next() % 80), distanceM: 2000))
            } else if day.weekday == 4 || day.weekday == 6 {
                let start = clock.date(day, minutes: 17 * 60 + 30, in: tz)
                workouts.append(Workout(id: rng.uuid(), kind: .strength, start: start, end: start.addingTimeInterval(65 * 60), activeKcal: 280))
            }
            if back == 0 { workouts = workouts.filter { $0.end < now } }
            l.workouts += workouts
            let target = TargetEngine.compute(settings: l.settings, workouts: workouts).totalMl
            l.days[day.description] = DayPlan(targetMl: target, windowStartMin: l.settings.windowStartMin,
                                              windowEndMin: l.settings.windowEndMin, timeZoneID: tz.identifier,
                                              wet: !workouts.isEmpty, modified: now)
            let curve = Race.curve(for: l.days[day.description]!, day: day, clock: clock)
            let style = back == 0 ? 0 : Int(rng.next() % 20)
            l.drinks += drinks(curve: curve, style: style, until: back == 0 ? now : nil, rng: &rng, tz: tz, l: &l)
        }
        PitWall.store.update { $0 = l }
        PitWall.mutate(.edited) { _ in }
    }

    private static func drinks(curve: PaceCurve, style: Int, until: Date?, rng: inout SplitMix, tz: TimeZone, l: inout Ledger) -> [Drink] {
        var out: [Drink] = []
        var intake = 0
        // style: 0–11 tidy, 12–15 sloppy, 16–17 evening chug, 18 DNF, 19 day off (no data)
        if style == 19 { return [] }
        let lag = style < 12 ? 120 : (style < 16 ? 480 : 900)
        let stopAt = style == 18 ? curve.targetMl * 0.7 : curve.targetMl + 100
        var t = curve.start.addingTimeInterval(Double(rng.next() % 30) * 60)
        let end = min(until ?? curve.end, curve.end)
        while t < end, Double(intake) < stopAt {
            let expected = curve.expected(at: t)
            if expected - Double(intake) > Double(lag) - Double(rng.next() % 120) || out.isEmpty && t > curve.start.addingTimeInterval(1800) {
                let tyre: Tyre = rng.next() % 3 == 0 ? .medium : .soft
                let ml = l.settings.tyres[tyre]
                let answered = rng.next() % 3 == 0
                let pit = answered ? PitStop.time(response: Double(rng.next() % 400)) : nil
                if answered { l.firedCalls.append(t.addingTimeInterval(-(pit ?? 2) * 60)) }
                out.append(Drink(id: rng.uuid(), ml: ml, date: t, timeZone: tz, tyre: tyre, source: rng.next() % 4 == 0 ? .watch : .phone, pitStop: pit))
                intake += ml
            }
            t = t.addingTimeInterval(Double(10 + rng.next() % 25) * 60)
        }
        // Tidy days top up in the last stint and take the flag; sloppy ones finish just classified.
        if style < 16, until == nil, intake < Int(curve.targetMl) {
            let short = Int(curve.targetMl) - intake
            let topUp = style < 12 ? short : max(0, short - Int(curve.targetMl * 0.06))
            if topUp > 0 {
                out.append(Drink(id: rng.uuid(), ml: topUp, date: curve.end.addingTimeInterval(-45 * 60), timeZone: tz,
                                 tyre: l.settings.tyres.compound(for: topUp), source: .phone))
            }
        }
        if style == 16 || style == 17, until == nil {
            let chug = max(0, Int(curve.targetMl) - intake)
            out.append(Drink(id: rng.uuid(), ml: chug, date: curve.end.addingTimeInterval(-50 * 60), timeZone: tz, tyre: .inter, source: .phone))
        }
        return out
    }
    #endif
}

/// Tiny deterministic RNG so demo data (and screenshots) are reproducible.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// Deterministic UUIDs: the phone and the watch seed identical laps, so syncing dedupes them.
    mutating func uuid() -> UUID {
        let a = next(), b = next()
        let bytes = withUnsafeBytes(of: (a, b)) { Array($0) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
