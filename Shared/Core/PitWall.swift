import Foundation
import BoxBoxKit
import WidgetKit
import CryptoKit

/// The single pipeline every surface (app, widget button, Control Center, Siri, notification
/// action, watch) logs through:
///
///   1. coordinated read-modify-write of the ledger (log + refresh today's regulations + replan),
///   2. reschedule notifications (iPhone),
///   3. reload widgets / complications,
///   4. app-process extras installed at launch: watch sync, HealthKit, Live Activity.
enum PitWall {
    static let appGroup = (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? "group.com.jamespan.boxbox"
    static let store = LedgerStore.shared(appGroup: appGroup)

    enum Change {
        case logged(Drink)
        case edited
        case settings
        case synced
    }

    /// Side effects that only make sense in an app process (set by the app at launch).
    nonisolated(unsafe) static var afterChange: ((Ledger, Change) -> Void)?

    @discardableResult
    static func log(ml: Int, tyre: Tyre, source: Source, at date: Date = Clock.now, id: UUID = UUID()) -> (drink: Drink, ledger: Ledger) {
        let tz = TimeZone.current
        let (drink, ledger) = store.update { l -> (Drink, Ledger) in
            let d = l.log(ml: ml, tyre: tyre, source: source, at: date, tz: tz, id: id)
            refresh(&l, tz: tz)
            return (d, l)
        }
        didChange(ledger, .logged(drink))
        return (drink, ledger)
    }

    /// Any other change (edit, delete, settings, merge, workouts). Replans and fans out like a log.
    @discardableResult
    static func mutate(_ change: Change = .edited, _ body: (inout Ledger) -> Void) -> Ledger {
        let tz = TimeZone.current
        let ledger = store.update { l -> Ledger in
            body(&l)
            refresh(&l, tz: tz)
            return l
        }
        didChange(ledger, change)
        return ledger
    }

    /// Today's regulations + (on iPhone, the scheduler) a fresh pit-call plan.
    static func refresh(_ l: inout Ledger, tz: TimeZone) {
        let now = Clock.now
        l.refreshPlan(now: now, tz: tz)
        #if os(iOS)
        l.applyPlan(ReminderPlanner.plan(ledger: l, now: now, tz: tz), now: now)
        #endif
        l.prune(now: now)
    }

    static func didChange(_ ledger: Ledger, _ change: Change) {
        #if os(iOS)
        Notifications.schedule(ledger)
        #endif
        WidgetCenter.shared.reloadAllTimelines()
        afterChange?(ledger, change)
    }

    /// Same input → same UUID. Used for notification actions so the phone and the watch handling
    /// the same "+250 ml" tap produce one lap, not two.
    static func deterministicID(_ key: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // version 5-style
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
