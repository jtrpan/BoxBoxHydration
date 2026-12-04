import Foundation
import Testing
@testable import BoxBoxKit

@Suite struct ReminderPlannerTests {
    let day = DayKey(2026, 12, 4)
    let c = curve()
    var settings: Settings {
        var s = Settings()
        s.minIntervalMin = 45
        s.maxIntervalMin = 120
        return s
    }

    func gaps(_ calls: [PlannedCall]) -> [TimeInterval] {
        zip(calls.dropFirst(), calls).map { $0.date.timeIntervalSince($1.date) }
    }

    @Test func lightsOutCallAfterWindowStart() {
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 0, lastDrink: nil, lastCall: nil,
                                            now: at(2026, 12, 4, 6), settings: settings, tz: berlin)
        #expect(calls.first?.cue == .lightsOut)
        #expect(calls.first?.date == at(2026, 12, 4, 7, 30))
    }

    @Test func ignoredScheduleGetsDenserAndHitsMinInterval() {
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 0, lastDrink: nil, lastCall: nil,
                                            now: at(2026, 12, 4, 6), settings: settings, tz: berlin)
        let g = gaps(calls)
        #expect(g.allSatisfy { $0 >= 45 * 60 })
        #expect(g.last == TimeInterval(45 * 60))
        #expect(calls.contains { $0.cue == .safetyCar })
    }

    @Test func onPaceIsSpacedOut() {
        // Exactly on the curve at 12:00, just logged: next call is well past the minimum.
        let now = at(2026, 12, 4, 12)
        let intake = Int(c.expected(at: now))
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: intake, lastDrink: now, lastCall: nil,
                                            now: now, settings: settings, tz: berlin)
        let first = calls.first!.date.timeIntervalSince(now)
        #expect(first > 60 * 60)
        #expect(first <= 120 * 60)
    }

    @Test func farBehindCallsAtMinimum() {
        let now = at(2026, 12, 4, 15)
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 500, lastDrink: at(2026, 12, 4, 14, 50), lastCall: nil,
                                            now: now, settings: settings, tz: berlin)
        #expect(calls.first!.date == at(2026, 12, 4, 15, 35)) // last lap 14:50 + 45 min
        #expect(gaps(calls).allSatisfy { $0 == 45 * 60 })
        #expect(calls.allSatisfy { $0.cue == .safetyCar && $0.tyre == .soft })
    }

    @Test func quietWhenAhead() {
        // 2 L in by 09:00: way ahead. No calls until the curve has nearly caught up.
        let now = at(2026, 12, 4, 9)
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 2000, lastDrink: now, lastCall: nil,
                                            now: now, settings: settings, tz: berlin)
        let first = calls.first!
        #expect(first.date > c.time(reaching: 2000 - Race.purpleAhead * 3300))
        #expect(first.date.timeIntervalSince(now) > 3 * 3600)
    }

    @Test func loggingPushesNextCallOut() {
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 900, lastDrink: at(2026, 12, 4, 11, 10),
                                            lastCall: at(2026, 12, 4, 11), now: at(2026, 12, 4, 11, 10), settings: settings, tz: berlin)
        #expect(calls.first!.date >= at(2026, 12, 4, 11, 55))
    }

    @Test func respectsWindowEndAndCap() {
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 0, lastDrink: nil, lastCall: nil,
                                            now: at(2026, 12, 4, 6), settings: settings, tz: berlin)
        #expect(calls.count <= ReminderPlanner.maxCallsPerDay)
        #expect(calls.allSatisfy { $0.date <= at(2026, 12, 4, 21, 40) })
        let late = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 0, lastDrink: nil, lastCall: nil,
                                           now: at(2026, 12, 4, 21, 50), settings: settings, tz: berlin)
        #expect(late.isEmpty)
    }

    @Test func snoozeDelaysNextCall() {
        let now = at(2026, 12, 4, 15)
        let calls = ReminderPlanner.planDay(day: day, curve: c, intakeMl: 500, lastDrink: at(2026, 12, 4, 13), lastCall: at(2026, 12, 4, 14, 55),
                                            now: now, settings: settings, snoozeUntil: at(2026, 12, 4, 15, 20), tz: berlin)
        #expect(calls.first!.date >= at(2026, 12, 4, 15, 20))
    }

    @Test func remindersOff() {
        var s = settings
        s.remindersOn = false
        #expect(ReminderPlanner.planDay(day: day, curve: c, intakeMl: 0, lastDrink: nil, lastCall: nil,
                                        now: at(2026, 12, 4, 6), settings: s, tz: berlin).isEmpty)
    }

    @Test func threeDayPlanStaysUnderNotificationLimit() {
        var l = Ledger()
        l.settings.minIntervalMin = 15 // worst case
        let calls = ReminderPlanner.plan(ledger: l, now: at(2026, 12, 4, 6), tz: berlin)
        #expect(calls.count <= 48)
        #expect(Set(calls.map(\.day)).count == 3)
        #expect(Set(calls.map(\.id)).count == calls.count)
    }

    @Test func applyPlanMovesFiredCalls() {
        var l = Ledger()
        let fired = PlannedCall(id: "a", date: at(2026, 12, 4, 10), cue: .boxBox, deltaMl: 0, tyre: .soft, ml: 250, sector: 0, day: day, index: 0)
        let future = PlannedCall(id: "b", date: at(2026, 12, 4, 12), cue: .boxBox, deltaMl: 0, tyre: .soft, ml: 250, sector: 1, day: day, index: 1)
        l.plannedCalls = [fired, future]
        l.applyPlan([], now: at(2026, 12, 4, 11))
        #expect(l.firedCalls == [at(2026, 12, 4, 10)])
    }
}

@Suite struct RaceEngineerTests {
    @Test func placeholdersFilled() {
        let call = PlannedCall(id: "x", date: .now, cue: .behind, deltaMl: -400, tyre: .soft, ml: 250, sector: 1,
                               day: DayKey(2026, 12, 4), index: 0, since: "10:30")
        for pack in VoicePack.all {
            for i in 0..<12 {
                var c = call
                c.index = i
                for cue in [RadioCue.lightsOut, .boxBox, .behind, .safetyCar, .longGap] {
                    c.cue = cue
                    let m = RaceEngineer.message(for: c, pack: pack.id, units: .metric)
                    #expect(!m.body.contains("{"), "unfilled: \(m.body)")
                }
            }
        }
    }

    @Test func noRepeatsWithinADay() {
        let day = DayKey(2026, 12, 4)
        let pool = RaceEngineer.lines.filter { $0.cue == .boxBox }.count
        let lines = (0..<pool).map { RaceEngineer.line(.boxBox, seed: RaceEngineer.seed(day: day, index: $0)) }
        #expect(Set(lines).count == pool)
    }

    @Test func packFiltersTone() {
        let hype = (0..<20).map { RaceEngineer.line(.behind, pack: "hype", seed: $0) }
        let hypeLines = Set(RaceEngineer.lines.filter { $0.cue == .behind && $0.tone == .encouraging }.map(\.text))
        #expect(hype.allSatisfy { hypeLines.contains($0) })
    }

    @Test func largePool() {
        #expect(RaceEngineer.lines.count >= 70)
    }
}
