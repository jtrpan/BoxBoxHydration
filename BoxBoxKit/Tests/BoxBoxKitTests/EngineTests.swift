import Foundation
import Testing
@testable import BoxBoxKit

@Suite struct DayClockTests {
    let clock = DayClock(rolloverHour: 3)

    @Test func lateNightBelongsToPreviousDay() {
        #expect(clock.dayKey(for: at(2026, 12, 5, 2, 59), in: berlin) == DayKey(2026, 12, 4))
        #expect(clock.dayKey(for: at(2026, 12, 5, 3, 0), in: berlin) == DayKey(2026, 12, 5))
        #expect(clock.dayKey(for: at(2026, 12, 4, 23, 30), in: berlin) == DayKey(2026, 12, 4))
    }

    @Test func monthAndYearBoundaries() {
        #expect(clock.dayKey(for: at(2027, 1, 1, 1, 0), in: berlin) == DayKey(2026, 12, 31))
        #expect(DayKey(2026, 12, 31).adding(days: 1) == DayKey(2027, 1, 1))
        #expect(DayKey(2026, 3, 1).adding(days: -1) == DayKey(2026, 2, 28))
    }

    @Test func springForwardDayIs23Hours() {
        // Berlin 2026-03-29: 02:00 → 03:00.
        let b = clock.bounds(of: DayKey(2026, 3, 28), in: berlin)
        #expect(b.upperBound.timeIntervalSince(b.lowerBound) == 23 * 3600)
        let b2 = clock.bounds(of: DayKey(2026, 3, 29), in: berlin)
        #expect(b2.upperBound.timeIntervalSince(b2.lowerBound) == 24 * 3600)
        #expect(clock.dayKey(for: at(2026, 3, 29, 3, 30), in: berlin) == DayKey(2026, 3, 29))
    }

    @Test func fallBackDayIs25Hours() {
        // Berlin 2026-10-25: 03:00 → 02:00. The repeated hour belongs to the previous day.
        let b = clock.bounds(of: DayKey(2026, 10, 24), in: berlin)
        #expect(b.upperBound.timeIntervalSince(b.lowerBound) == 25 * 3600)
        let secondTwoThirty = at(2026, 10, 25, 1, 30).addingTimeInterval(2 * 3600) // 02:30 CET (second pass)
        #expect(clock.dayKey(for: secondTwoThirty, in: berlin) == DayKey(2026, 10, 24))
    }

    @Test func windowIsWallClockOnDSTDays() {
        let w = clock.window(of: DayKey(2026, 3, 29), startMin: 7 * 60, endMin: 22 * 60, in: berlin)
        #expect(w.upperBound.timeIntervalSince(w.lowerBound) == 15 * 3600)
        #expect(w.lowerBound == at(2026, 3, 29, 7))
    }

    @Test func windowAcrossMidnight() {
        let w = clock.window(of: DayKey(2026, 12, 4), startMin: 10 * 60, endMin: 60, in: berlin)
        #expect(w.lowerBound == at(2026, 12, 4, 10))
        #expect(w.upperBound == at(2026, 12, 5, 1))
    }

    @Test func travelKeepsDrinkOnItsOwnDay() {
        // 23:30 in Munich on the 4th is 17:30 in New York; it stays a Munich-4th drink.
        let d = drink(250, at(2026, 12, 4, 23, 30), tz: berlin)
        #expect(clock.dayKey(for: d) == DayKey(2026, 12, 4))
        // 01:30 in Munich on the 5th (before rollover) is still the 4th, even though NY reads 19:30 on the 4th.
        let late = drink(250, at(2026, 12, 5, 1, 30), tz: berlin)
        #expect(clock.dayKey(for: late) == DayKey(2026, 12, 4))
        // Same instant logged by someone already in New York: NY 4th, 19:30.
        let ny = drink(250, at(2026, 12, 5, 1, 30), tz: newYork)
        #expect(clock.dayKey(for: ny) == DayKey(2026, 12, 4))
        // And an instant that is the 5th in Munich but the 4th in NY splits by logged zone.
        let instant = at(2026, 12, 5, 4, 0) // Munich 04:00 on the 5th = NY 22:00 on the 4th
        #expect(clock.dayKey(for: drink(250, instant, tz: berlin)) == DayKey(2026, 12, 5))
        #expect(clock.dayKey(for: drink(250, instant, tz: newYork)) == DayKey(2026, 12, 4))
    }

    @Test func isoWeekAndWeekday() {
        #expect(DayKey(2026, 12, 7).weekday == 1)   // Monday
        #expect(DayKey(2026, 12, 6).weekday == 7)   // Sunday
        #expect(DayKey(2026, 12, 6).isoWeek != DayKey(2026, 12, 7).isoWeek)
        #expect(DayKey(2026, 12, 7).isoWeek == DayKey(2026, 12, 13).isoWeek)
    }

    @Test func dayKeyRoundTrip() throws {
        let k = DayKey(2026, 2, 9)
        #expect(k.description == "2026-02-09")
        #expect(DayKey("2026-02-09") == k)
        let data = try JSONEncoder().encode([k])
        #expect(try JSONDecoder().decode([DayKey].self, from: data) == [k])
    }
}

@Suite struct TargetEngineTests {
    let swim45 = Workout(kind: .swim, start: at(2026, 12, 4, 7), end: at(2026, 12, 4, 7, 45))

    @Test func baselineForJames() {
        #expect(TargetEngine.baseMl(weightKg: 84, mlPerKg: 33) == 2800)
        #expect(TargetEngine.baseMl(weightKg: 84, mlPerKg: 35) == 2900)
    }

    @Test func twoKmSwimAdds400to500() {
        let ml = TargetEngine.trainingMl(swim45)
        #expect((400...500).contains(ml))
        #expect(ml == 450)
        // With energy: 40 min, 450 kcal (hard session) → capped intensity → 500 ml.
        let hard = Workout(kind: .swim, start: at(2026, 12, 4, 7), end: at(2026, 12, 4, 7, 40), activeKcal: 450)
        #expect(TargetEngine.trainingMl(hard) == 500)
        // Low reported energy never discounts a swim below the base rate.
        let lazyWatch = Workout(kind: .swim, start: at(2026, 12, 4, 7), end: at(2026, 12, 4, 7, 48), activeKcal: 120)
        #expect(TargetEngine.trainingMl(lazyWatch) == 400)
    }

    @Test func otherSports() {
        let lift = Workout(kind: .strength, start: at(2026, 12, 4, 17), end: at(2026, 12, 4, 18))
        #expect(TargetEngine.trainingMl(lift) == 400)
        let walk = Workout(kind: .walk, start: at(2026, 12, 4, 17), end: at(2026, 12, 4, 17, 8))
        #expect(TargetEngine.trainingMl(walk) == 0) // under 10 min
    }

    @Test func explanationAndTotal() {
        let b = TargetEngine.compute(settings: Settings(), workouts: [swim45])
        #expect(b.totalMl == 3250)
        #expect(b.wet)
        #expect(b.explanation() == "3.25 L = 2.8 L base + 0.45 L swim")
        let rest = TargetEngine.compute(settings: Settings(), workouts: [])
        #expect(rest.totalMl == 2800)
        #expect(!rest.wet)
        #expect(rest.explanation() == "2.8 L = 2.8 L base")
    }

    @Test func groupsSameSport() {
        let second = Workout(kind: .swim, start: at(2026, 12, 4, 18), end: at(2026, 12, 4, 18, 45))
        let b = TargetEngine.compute(settings: Settings(), workouts: [second, swim45])
        #expect(b.items.count == 1)
        #expect(b.items[0].ml == 900)
    }

    @Test func overrideWins() {
        var s = Settings()
        s.targetOverrideMl = 3000
        let b = TargetEngine.compute(settings: s, workouts: [swim45])
        #expect(b.totalMl == 3000)
        #expect(b.computedMl == 3250)
        #expect(b.explanation().hasPrefix("3 L (manual override"))
    }

    @Test func heatOnlyWhenEnabled() {
        var s = Settings()
        #expect(TargetEngine.compute(settings: s, workouts: [], maxTempC: 31).totalMl == 2800)
        s.heatEnabled = true
        #expect(TargetEngine.compute(settings: s, workouts: [], maxTempC: 31).totalMl == 3300)
        #expect(TargetEngine.compute(settings: s, workouts: [], maxTempC: 18).totalMl == 2800)
    }

    @Test func trainingIsCapped() {
        let marathon = Workout(kind: .run, start: at(2026, 12, 4, 7), end: at(2026, 12, 4, 13))
        #expect(TargetEngine.compute(settings: Settings(), workouts: [marathon]).totalMl == 2800 + TargetEngine.maxTrainingMl)
    }
}

@Suite struct PaceCurveTests {
    let c = curve()

    @Test func endpointsAndMonotonic() {
        #expect(c.fraction(x: 0) == 0)
        #expect(abs(c.fraction(x: 1) - 1) < 1e-9)
        var last = -1.0
        for i in 0...100 {
            let f = c.fraction(x: Double(i) / 100)
            #expect(f >= last)
            last = f
        }
        #expect(c.expected(at: at(2026, 12, 4, 6)) == 0)
        #expect(abs(c.expected(at: at(2026, 12, 4, 23)) - 3300) < 1e-6)
    }

    @Test func frontLoadedWithTaper() {
        #expect(c.fraction(x: 0.5) > 0.55)
        let shares = c.sectors.map { c.fraction(at: $0.upperBound) - c.fraction(at: $0.lowerBound) }
        #expect(shares[0] > shares[1] && shares[1] > shares[2])
        #expect(abs(shares.reduce(0, +) - 1) < 1e-9)
        #expect(shares[2] > 0.15) // tapers, doesn't stop
    }

    @Test func inverseRoundTrips() {
        for ml in stride(from: 0.0, through: 3300, by: 275) {
            let t = c.time(reaching: ml)
            #expect(abs(c.expected(at: t) - ml) < 0.5)
        }
        let flat = PaceCurve(window: c.start..<c.end, targetMl: 3000, taper: 0)
        #expect(abs(flat.expected(at: flat.time(reaching: 1500)) - 1500) < 0.5)
    }

    @Test func sectors() {
        #expect(c.sector(at: at(2026, 12, 4, 6)) == nil)
        #expect(c.sector(at: at(2026, 12, 4, 7)) == 0)
        #expect(c.sector(at: at(2026, 12, 4, 12, 1)) == 1)
        #expect(c.sector(at: at(2026, 12, 4, 21, 59)) == 2)
        #expect(c.sector(at: at(2026, 12, 4, 22)) == nil)
    }
}

@Suite struct RaceTests {
    @Test func flags() {
        #expect(Race.flag(deltaMl: 200, targetMl: 3300) == .purple)
        #expect(Race.flag(deltaMl: 0, targetMl: 3300) == .green)
        #expect(Race.flag(deltaMl: -250, targetMl: 3300) == .green)
        #expect(Race.flag(deltaMl: -300, targetMl: 3300) == .yellow)
        #expect(Race.isSafetyCar(deltaMl: -900, targetMl: 3300))
        #expect(!Race.isSafetyCar(deltaMl: -700, targetMl: 3300))
    }

    @Test func catchUpNeverExceedsSafeRate() {
        // 2 L behind at 20:00 with 2 h left: plan spreads sips, accepts a shortfall, never > 1 L/h.
        let p = Race.catchUp(intakeMl: 1300, targetMl: 3300, now: at(2026, 12, 4, 20), windowEnd: at(2026, 12, 4, 22))!
        #expect(p.sipMl <= 250)
        #expect(Double(p.sipMl) * 60 / Double(p.everyMinutes) <= 1000)
        #expect(p.shortfallMl > 0)
        #expect(p.projectedMl + p.shortfallMl == 3300)
    }

    @Test func snapshotSectorsAndDelta() {
        var l = Ledger()
        l.settings.modified = .now
        l.days["2026-12-04"] = plan()
        l.drinks = [drink(500, at(2026, 12, 4, 8)), drink(500, at(2026, 12, 4, 10))]
        let s = Race.snapshot(l, now: at(2026, 12, 4, 13), tz: berlin)
        #expect(s.intakeMl == 1000)
        #expect(s.targetMl == 3300)
        #expect(s.deltaMl < 0)
        #expect(s.currentSector == 1)
        if case .done = s.sectors[0] {} else { Issue.record("sector 1 should be done") }
        if case .live = s.sectors[1] {} else { Issue.record("sector 2 should be live") }
        #expect(s.sectors[2] == .upcoming)
    }

    @Test func refreshPlanAddsWetRace() {
        var l = Ledger()
        l.workouts = [Workout(kind: .swim, start: at(2026, 12, 4, 7), end: at(2026, 12, 4, 7, 45))]
        let b = l.refreshPlan(now: at(2026, 12, 4, 9), tz: berlin)
        #expect(b.totalMl == 3250)
        #expect(l.days["2026-12-04"]?.wet == true)
        #expect(l.days["2026-12-04"]?.targetMl == 3250)
    }
}
