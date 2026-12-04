import Foundation
import Testing
@testable import BoxBoxKit

@Suite struct ScoringTests {
    let day = DayKey(2026, 12, 4)
    let clock = DayClock()

    @Test func consistentDayWinsP1() {
        let r = Scoring.result(day: day, plan: plan(), drinks: idealDrinks(curve()), clock: clock)
        #expect(r.position == 1)
        #expect(r.chequered)
        #expect(!r.safetyCar)
        #expect(r.points >= 25)
    }

    @Test func eveningChugFinishesP8() {
        // 1.3 L spread through the day, then 2 L at 21:00 to "hit the target".
        let drinks = [
            drink(250, at(2026, 12, 4, 8)), drink(250, at(2026, 12, 4, 10, 30)), drink(300, at(2026, 12, 4, 13)),
            drink(250, at(2026, 12, 4, 15, 30)), drink(250, at(2026, 12, 4, 18)), drink(2000, at(2026, 12, 4, 21)),
        ]
        let r = Scoring.result(day: day, plan: plan(), drinks: drinks, clock: clock)
        #expect(r.chequered)
        #expect(r.position == 8)
        #expect(r.safetyCar)
        #expect(r.points == 4)
    }

    @Test func everythingAtNineIsOutsideThePoints() {
        let r = Scoring.result(day: day, plan: plan(), drinks: [drink(3300, at(2026, 12, 4, 21))], clock: clock)
        #expect(r.chequered)
        #expect(r.position! > 10)
        #expect(r.points == 0)
    }

    @Test func under90PercentIsDNF() {
        let r = Scoring.result(day: day, plan: plan(), drinks: [drink(2900, at(2026, 12, 4, 12))], clock: clock)
        #expect(r.position == nil)
        #expect(r.points == 0)
        let classified = Scoring.result(day: day, plan: plan(), drinks: idealDrinks(curve(target: 3000)), clock: clock)
        #expect(classified.position != nil) // 3000/3300 = 91 %
    }

    @Test func positionsAreMonotonic() {
        var last = 0
        for e in stride(from: 0.0, through: 1.2, by: 0.01) {
            let p = Scoring.position(error: e)
            #expect(p >= last && p <= 20)
            last = p
        }
        #expect(Scoring.position(error: 0) == 1)
    }

    @Test func bonuses() {
        let wet = Scoring.result(day: day, plan: plan(wet: true), drinks: idealDrinks(curve()), clock: clock)
        let dry = Scoring.result(day: day, plan: plan(), drinks: idealDrinks(curve()), clock: clock)
        #expect(wet.points == dry.points + Scoring.wetBonus)
        // Front-loaded morning: purple first sector earns its bonus point.
        var drinks = idealDrinks(curve())
        drinks.append(drink(400, at(2026, 12, 4, 7, 5)))
        let purple = Scoring.result(day: day, plan: plan(), drinks: drinks, clock: clock)
        #expect(purple.sectors[0] == .purple)
        #expect(purple.points == Scoring.points(position: purple.position) + purple.purpleSectors)
    }

    @Test func resultsSkipToday() {
        var l = Ledger()
        l.days["2026-12-03"] = plan()
        l.drinks = [drink(500, at(2026, 12, 3, 9)), drink(500, at(2026, 12, 4, 9))]
        let rs = Scoring.results(l, today: day, tz: berlin)
        #expect(rs.map(\.day) == [DayKey(2026, 12, 3)])
    }
}

@Suite struct PitStopTests {
    @Test func mapping() {
        #expect(PitStop.time(response: 0) == 1.8)
        #expect(PitStop.time(response: 20)! < PitStop.legendary)
        #expect(PitStop.time(response: 120) == 2.4)
        #expect(PitStop.time(response: 900) == 6.0)
        #expect(PitStop.time(response: 901) == nil)
        #expect(PitStop.time(response: -1) == nil)
    }

    @Test func onlyFirstLapAnswersACall() {
        let call = at(2026, 12, 4, 10)
        let first = drink(250, at(2026, 12, 4, 10, 2))
        #expect(PitStop.evaluate(at: first.date, calls: [call], drinks: []) == 2.4)
        #expect(PitStop.evaluate(at: at(2026, 12, 4, 10, 5), calls: [call], drinks: [first]) == nil)
        #expect(PitStop.evaluate(at: at(2026, 12, 4, 10, 20), calls: [call], drinks: []) == nil)
    }

    @Test func ledgerLogRecordsPitStop() {
        var l = Ledger()
        l.firedCalls = [at(2026, 12, 4, 10)]
        let d = l.log(ml: 250, tyre: .soft, source: .notification, at: at(2026, 12, 4, 10).addingTimeInterval(10), tz: berlin)
        #expect(d.pitStop != nil && d.pitStop! < PitStop.legendary)
    }
}

@Suite struct StreakTests {
    let today = DayKey(2026, 12, 17) // Thursday

    func flags(_ days: [Int]) -> Set<DayKey> { Set(days.map { DayKey(2026, 12, $0) }) }

    @Test func consecutive() {
        let s = Streaks.compute(chequered: flags(Array(10...16)), firstDay: DayKey(2026, 12, 10), today: today, todayChequered: false)
        #expect(s.current == 7)
        #expect(s.best == 7)
        #expect(s.freezeAvailable)
    }

    @Test func todayCountsOnceFinished() {
        let s = Streaks.compute(chequered: flags(Array(10...16)), firstDay: DayKey(2026, 12, 10), today: today, todayChequered: true)
        #expect(s.current == 8)
    }

    @Test func freezeBridgesOneMissPerWeek() {
        // Missed Tue 15th; Mon 14th and Wed 16th flagged. Week of 14th has its freeze.
        let s = Streaks.compute(chequered: flags([10, 11, 12, 13, 14, 16]), firstDay: DayKey(2026, 12, 10), today: today, todayChequered: false)
        #expect(s.current == 6)
        #expect(s.frozen == [DayKey(2026, 12, 15)])
        #expect(!s.freezeAvailable)
    }

    @Test func twoMissesInOneWeekBreak() {
        let s = Streaks.compute(chequered: flags([10, 11, 12, 13, 14, 16]), firstDay: DayKey(2026, 12, 10), today: DayKey(2026, 12, 19), todayChequered: false)
        // Today is Sat 19th. Walking back: 18th missed uses this week's freeze, 17th missed too → broken.
        #expect(s.current == 0)
        #expect(s.best == 6)
    }

    @Test func freezeAtStartOfHistoryDoesNotCount() {
        let s = Streaks.compute(chequered: flags([16]), firstDay: DayKey(2026, 12, 15), today: today, todayChequered: false)
        #expect(s.current == 1)
        #expect(s.frozen.isEmpty)
        #expect(s.freezeAvailable)
    }

    @Test func noHistory() {
        let s = Streaks.compute(chequered: [], firstDay: nil, today: today, todayChequered: false)
        #expect(s.current == 0 && s.best == 0)
    }
}

@Suite struct SeasonAndTrophyTests {
    func result(_ d: DayKey, pos: Int?, purple: Int = 0, chequered: Bool = true, wet: Bool = false, sc: Bool = false, pit: Double? = nil) -> RaceResult {
        let sectors = (0..<3).map { $0 < purple ? Flag.purple : .green }
        return RaceResult(day: d, targetMl: 3300, intakeMl: 3300, position: pos, points: Scoring.points(position: pos) + purple,
                          sectors: sectors, chequered: chequered, safetyCar: sc, wet: wet, trackingError: 0, fastestPitStop: pit, laps: 10)
    }

    @Test func seasonsGroupByMonth() {
        let rs = [result(DayKey(2026, 11, 30), pos: 1), result(DayKey(2026, 12, 1), pos: 2), result(DayKey(2026, 12, 2), pos: nil)]
        let seasons = Seasons.group(rs)
        #expect(seasons.map(\.id) == ["2026-11", "2026-12"])
        #expect(seasons[1].points == 18)
        #expect(seasons[1].dnfs == 1)
        #expect(seasons[1].cumulative.map(\.points) == [18, 18])
        #expect(seasons[1].name == "December 2026")
    }

    @Test func trophies() {
        let start = DayKey(2026, 11, 1)
        var rs = (0..<30).map { result(start.adding(days: $0), pos: 1, purple: 3) }
        rs[4].wet = true
        rs[5] = result(start.adding(days: 5), pos: 1, purple: 3, wet: true, pit: 1.9)
        let t = Trophies.evaluate(CareerStats(results: rs, totalLaps: 300, bestStreak: 30))
        let earned = Set(t.filter { $0.earned != nil }.map(\.id))
        for id in ["first_lap", "first_flag", "podium", "winner", "grand_chelem", "hat_trick", "metronome",
                   "iron_man", "no_safety_car", "pit_crew", "purple_patch", "centurion", "champion"] {
            #expect(earned.contains(id), "missing \(id)")
        }
        #expect(!earned.contains("wet_master"))
        #expect(t.first { $0.id == "wet_master" }!.progress == 0.4)
    }

    @Test func garageUnlocksByPoints() {
        #expect(Garage.items(.livery).filter { $0.unlocked(careerPoints: 0) }.count == 2)
        #expect(Garage.next(careerPoints: 0)?.points == 50)
        #expect(Garage.all.allSatisfy { $0.unlocked(careerPoints: 10_000) })
    }
}
