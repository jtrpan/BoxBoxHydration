import Foundation
import BoxBoxKit

/// Debug-only launch arguments for screenshots and manual testing:
///   -demo          seed ~75 days of plausible history (wipes the local ledger)
///   -onboarding    show onboarding again
///   -tab <name>    start on a tab (race, timing, telemetry, garage, setup)
///   -gallery       open the widget gallery (renders every widget family in-app)
enum Demo {
    static var initialTab: AppTab? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tab"), i + 1 < args.count { return AppTab(rawValue: args[i + 1]) }
        #endif
        return nil
    }

    static var showGallery: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-gallery")
        #else
        false
        #endif
    }

    /// `-gallery large` shows the large widget + Live Activity page.
    static var galleryLarge: Bool { ProcessInfo.processInfo.arguments.contains("large") }

    #if DEBUG
    static func applyLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demo") { seed() }
        if args.contains("-onboarding") { PitWall.store.update { $0.settings.onboarded = false } }
    }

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

        for back in stride(from: 75, through: 0, by: -1) {
            let day = today.adding(days: -back)
            let swim = day.weekday == 2 || day.weekday == 5
            var workouts: [Workout] = []
            if swim {
                let start = clock.date(day, minutes: 7 * 60 + 10, in: tz)
                workouts.append(Workout(kind: .swim, start: start, end: start.addingTimeInterval(45 * 60), activeKcal: 380 + Double(rng.next() % 80), distanceM: 2000))
            } else if day.weekday == 4 || day.weekday == 6 {
                let start = clock.date(day, minutes: 17 * 60 + 30, in: tz)
                workouts.append(Workout(kind: .strength, start: start, end: start.addingTimeInterval(65 * 60), activeKcal: 280))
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
                out.append(Drink(ml: ml, date: t, timeZone: tz, tyre: tyre, source: rng.next() % 4 == 0 ? .watch : .phone, pitStop: pit))
                intake += ml
            }
            t = t.addingTimeInterval(Double(10 + rng.next() % 25) * 60)
        }
        if style == 16 || style == 17, until == nil {
            let chug = max(0, Int(curve.targetMl) - intake)
            out.append(Drink(ml: chug, date: curve.end.addingTimeInterval(-50 * 60), timeZone: tz, tyre: .inter, source: .phone))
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
}
