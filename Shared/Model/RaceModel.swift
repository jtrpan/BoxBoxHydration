import SwiftUI
import Observation
import BoxBoxKit

/// The app-side view of the ledger (iPhone + watch). Reads go through `snapshot`/`results`,
/// recomputed on every change from any process (Darwin notification) and on a clock tick.
@Observable @MainActor
final class RaceModel {
    struct Toast: Identifiable, Equatable {
        let id = UUID()
        let drink: Drink?
        let message: String
        let pitStop: Double?
    }

    private(set) var ledger: Ledger
    private(set) var snapshot: RaceSnapshot
    private(set) var results: [RaceResult] = []
    private(set) var streak = StreakInfo(current: 0, best: 0, frozen: [], freezeAvailable: true)
    var toast: Toast?
    var celebrate = false
    var newTrophy: Achievement?

    @ObservationIgnored private var observer: LedgerObserver?
    @ObservationIgnored private var lastResultsDay: DayKey?

    init() {
        let l = PitWall.store.read()
        ledger = l
        snapshot = Race.snapshot(l, now: Clock.now)
        recompute(full: true)
        observer = LedgerObserver { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    // MARK: Derived

    var settings: Settings { ledger.settings }
    var livery: Livery { .named(ledger.settings.livery) }
    var units: Units { ledger.settings.units }
    var careerPoints: Int { results.reduce(0) { $0 + $1.points } }
    var breakdown: TargetBreakdown { ledger.breakdown(for: snapshot.day, tz: .current) }
    var today: RaceResult {
        Scoring.result(day: snapshot.day, plan: ledger.plan(for: snapshot.day, tz: .current, now: Clock.now),
                       drinks: snapshot.laps, clock: ledger.settings.clock)
    }
    var seasons: [Season] { Seasons.group(results + [today]) }
    var trophies: [Achievement] {
        Trophies.evaluate(CareerStats(results: results, totalLaps: ledger.liveDrinks.count, bestStreak: streak.best))
    }
    var hasHistory: Bool { !ledger.liveDrinks.isEmpty }

    // MARK: Refresh

    func reload() {
        ledger = PitWall.store.read()
        recompute(full: true)
    }

    /// Clock tick: the pace curve moves even when nothing is logged.
    func tick() {
        snapshot = Race.snapshot(ledger, now: Clock.now)
        if snapshot.day != lastResultsDay { recompute(full: true) }
    }

    private func recompute(full: Bool) {
        snapshot = Race.snapshot(ledger, now: Clock.now)
        guard full else { return }
        results = Scoring.results(ledger, today: snapshot.day, tz: .current)
        lastResultsDay = snapshot.day
        streak = Streaks.compute(chequered: Set(results.filter(\.chequered).map(\.day)), firstDay: results.first?.day,
                                 today: snapshot.day, todayChequered: snapshot.chequered)
    }

    private func apply(_ l: Ledger) {
        ledger = l
        recompute(full: true)
    }

    // MARK: Actions

    func log(_ tyre: Tyre, ml: Int? = nil, source: Source) {
        let wasChequered = snapshot.chequered
        let before = Set(trophies.filter { $0.earned != nil }.map(\.id))
        let amount = ml ?? ledger.settings.tyres[tyre]
        let (drink, l) = PitWall.log(ml: amount, tyre: ml == nil ? tyre : ledger.settings.tyres.compound(for: amount), source: source)
        apply(l)
        toast = Toast(drink: drink, message: radioLine(for: drink), pitStop: drink.pitStop)
        if !wasChequered && snapshot.chequered { celebrate = true }
        newTrophy = trophies.first { $0.earned != nil && !before.contains($0.id) }
    }

    func undo() {
        guard let d = toast?.drink else { return }
        apply(PitWall.mutate { $0.delete(d.id, now: Clock.now) })
        toast = Toast(drink: nil, message: "Lap deleted. As you were.", pitStop: nil)
    }

    func delete(_ id: UUID) {
        apply(PitWall.mutate { $0.delete(id, now: Clock.now) })
    }

    func edit(_ id: UUID, ml: Int, date: Date) {
        apply(PitWall.mutate { $0.edit(id, ml: ml, date: date, now: Clock.now) })
    }

    func updateSettings(_ body: (inout Settings) -> Void) {
        apply(PitWall.mutate(.settings) {
            body(&$0.settings)
            $0.settings.modified = Clock.now
        })
    }

    func updateLedger(_ change: PitWall.Change = .edited, _ body: (inout Ledger) -> Void) {
        apply(PitWall.mutate(change, body))
    }

    private func radioLine(for d: Drink) -> String {
        let s = snapshot
        let seed = Int(Clock.now.timeIntervalSince1970) % 997
        var vars = ["ml": Format.volume(d.ml, units), "tyre": d.tyre.name, "tyreLower": d.tyre.name.lowercased(),
                    "deltaSigned": Format.delta(s.deltaMl, units), "target": Format.volume(s.targetMl, units)]
        if let p = d.pitStop {
            vars["time"] = String(format: "%.1f", p)
            return RaceEngineer.line(p < PitStop.legendary ? .pitStopLegend : .pitStopGood, pack: settings.voice, seed: seed, vars: vars)
        }
        if s.chequered { return RaceEngineer.line(.chequered, pack: settings.voice, seed: seed, vars: vars) }
        if s.flag == .purple { return RaceEngineer.line(.purple, pack: settings.voice, seed: seed, vars: vars) }
        return RaceEngineer.line(.lapLogged, pack: settings.voice, seed: seed, vars: vars)
    }
}
