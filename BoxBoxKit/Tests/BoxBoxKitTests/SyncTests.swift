import Foundation
import Testing
@testable import BoxBoxKit

@Suite struct MergeTests {
    func payload(_ drinks: [Drink]) -> SyncPayload {
        var p = SyncPayload()
        p.drinks = drinks
        return p
    }

    @Test func idempotentAndNoDoubleCount() {
        let d = drink(250, at(2026, 12, 4, 9))
        var phone = Ledger()
        phone.merge(payload([d]))
        phone.merge(payload([d]))
        #expect(phone.drinks.count == 1)
        let changed = phone.merge(payload([d]))
        #expect(!changed)
    }

    @Test func commutative() {
        let a = drink(250, at(2026, 12, 4, 9))
        var b = a
        b.ml = 500
        b.modified = a.modified.addingTimeInterval(10)
        var x = Ledger(), y = Ledger()
        x.merge(payload([a])); x.merge(payload([b]))
        y.merge(payload([b])); y.merge(payload([a]))
        #expect(x.drinks == y.drinks)
        #expect(x.drinks.first?.ml == 500)
    }

    @Test func tombstoneSurvivesStaleCopy() {
        var watch = Ledger()
        let d = watch.log(ml: 250, tyre: .soft, source: .watch, at: at(2026, 12, 4, 9), tz: berlin)
        var phone = Ledger()
        phone.merge(watch.payload(now: at(2026, 12, 4, 9)))
        phone.delete(d.id, now: at(2026, 12, 4, 9, 1))
        // The watch re-sends its stale (undeleted) copy: delete must stick.
        phone.merge(payload([d]))
        #expect(phone.liveDrinks.isEmpty)
        watch.merge(phone.payload(now: at(2026, 12, 4, 9, 2)))
        #expect(watch.liveDrinks.isEmpty)
    }

    @Test func tieGoesToTombstone() {
        let d = drink(250, at(2026, 12, 4, 9))
        var dead = d
        dead.deleted = true
        var l = Ledger()
        l.merge(payload([dead]))
        l.merge(payload([d]))
        #expect(l.liveDrinks.isEmpty)
    }

    @Test func deterministicIdLogsOnce() {
        var l = Ledger()
        let id = UUID()
        l.log(ml: 250, tyre: .soft, source: .notification, at: at(2026, 12, 4, 9), id: id)
        l.log(ml: 250, tyre: .soft, source: .watch, at: at(2026, 12, 4, 9).addingTimeInterval(1), id: id)
        #expect(l.drinks.count == 1)
    }

    @Test func settingsAndPlanLastWriterWins() {
        var phone = Ledger()
        phone.settings.weightKg = 86
        phone.settings.modified = at(2026, 12, 4, 10)
        var watch = Ledger()
        watch.settings.modified = at(2026, 12, 4, 9)
        watch.merge(phone.payload(now: at(2026, 12, 4, 10)))
        #expect(watch.settings.weightKg == 86)
        var older = phone.payload(now: at(2026, 12, 4, 10))
        older.settings?.weightKg = 70
        older.settings?.modified = at(2026, 12, 4, 8)
        watch.merge(older)
        #expect(watch.settings.weightKg == 86)
    }

    @Test func payloadRoundTripsThroughJSON() {
        var l = Ledger()
        l.log(ml: 500, tyre: .medium, source: .phone, at: at(2026, 12, 4, 9), tz: berlin)
        let data = l.payload(now: at(2026, 12, 4, 10)).encoded()
        let back = SyncPayload.decode(data)!
        #expect(back.drinks == l.drinks)
        #expect(back.settings == l.settings)
    }

    @Test func editAndDeleteBumpClock() {
        var l = Ledger()
        let d = l.log(ml: 250, tyre: .soft, source: .phone, at: at(2026, 12, 4, 9))
        l.edit(d.id, ml: 750, now: at(2026, 12, 4, 9))
        #expect(l.drinks[0].ml == 750)
        #expect(l.drinks[0].tyre == .hard)
        #expect(l.drinks[0].modified > d.modified)
    }

    @Test func pruneDropsOldTombstones() {
        var l = Ledger()
        let d = l.log(ml: 250, tyre: .soft, source: .phone, at: at(2026, 11, 1, 9))
        l.delete(d.id, now: at(2026, 11, 1, 10))
        l.prune(now: at(2026, 12, 4, 9))
        #expect(l.drinks.isEmpty)
    }

    @Test func lapAmountsAreClamped() {
        var l = Ledger()
        let big = l.log(ml: 5000, tyre: .inter, source: .shortcut, at: .now)
        let tiny = l.log(ml: 0, tyre: .inter, source: .shortcut, at: .now)
        #expect(big.ml == 1500)
        #expect(tiny.ml == 10)
    }
}

@Suite struct StoreTests {
    func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("boxbox-\(UUID().uuidString)/ledger.json")
    }

    @Test func roundTrip() {
        let store = LedgerStore(url: tempURL())
        #expect(store.read().drinks.isEmpty)
        store.update { $0.log(ml: 250, tyre: .soft, source: .phone, at: at(2026, 12, 4, 9)) }
        store.update { $0.settings.livery = "neon" }
        let l = store.read()
        #expect(l.drinks.count == 1)
        #expect(l.settings.livery == "neon")
    }

    @Test func toleratesMissingKeysAndKeepsUnreadableFiles() throws {
        let url = tempURL()
        let store = LedgerStore(url: url)
        // Old/partial file: missing most keys → defaults, no data loss.
        try #"{"settings":{"weightKg":90},"drinks":[]}"#.data(using: .utf8)!.write(to: url)
        let l = store.read()
        #expect(l.settings.weightKg == 90)
        #expect(l.settings.mlPerKg == 33)
        // Garbage: read returns empty but the bad file is preserved next to it.
        try Data("not json".utf8).write(to: url)
        #expect(store.read().drinks.isEmpty)
        let siblings = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        #expect(siblings.contains { $0.hasPrefix("ledger-unreadable-") })
    }

    @Test func concurrentWritersDontLoseLaps() async {
        let store = LedgerStore(url: tempURL())
        await withTaskGroup(of: Void.self) { g in
            for i in 0..<40 {
                g.addTask { store.update { $0.log(ml: 100 + i, tyre: .inter, source: .phone, at: .now) } }
            }
        }
        #expect(store.read().drinks.count == 40)
    }

    @Test func csvExport() {
        var l = Ledger()
        l.log(ml: 250, tyre: .soft, source: .phone, at: at(2026, 12, 5, 1, 30), tz: berlin)
        let csv = CSV.laps(l)
        #expect(csv.hasPrefix("race_day,logged_at"))
        #expect(csv.contains("2026-12-04,2026-12-05T01:30:00+01:00,Europe/Berlin,250,soft,phone,"))
    }
}
