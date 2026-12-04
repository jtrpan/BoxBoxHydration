import Foundation
import UserNotifications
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
        if args.contains("-demo") { DemoData.seed() }
        if args.contains("-onboarding") { PitWall.store.update { $0.settings.onboarded = false } }
        if args.contains("-selftest") { Task { await selfTest() } }
        if let i = args.firstIndex(of: "-livery"), i + 1 < args.count {
            let id = args[i + 1]
            PitWall.store.update { $0.settings.livery = id; $0.settings.modified = Clock.now }
        }
    }

    /// Runtime check of the real pipeline (simctl can't grant notification permission, so this uses
    /// provisional authorization). Writes selftest.json next to the ledger.
    @MainActor
    static func selfTest() async {
        var r: [String: Any] = [:]
        let center = UNUserNotificationCenter.current()
        r["authorized"] = (try? await center.requestAuthorization(options: [.provisional, .alert, .sound])) ?? false
        let before = PitWall.store.read().liveDrinks.count
        PitWall.log(ml: 250, tyre: .soft, source: .phone)
        // The same "+250 ml" action arriving on both devices must land once.
        Notifications.handle(action: Notifications.Action.soft.rawValue, callKey: "pit-selftest|0", source: .notification)
        Notifications.handle(action: Notifications.Action.soft.rawValue, callKey: "pit-selftest|0", source: .watch)
        // A later call that reuses the same request id ("pit-<day>-0" after a replan) must still log.
        Notifications.handle(action: Notifications.Action.soft.rawValue, callKey: "pit-selftest|1", source: .notification)
        Notifications.handle(action: Notifications.Action.snooze.rawValue, callKey: "pit-selftest|1", source: .notification)
        try? await Task.sleep(for: .seconds(2))
        let after = PitWall.store.read()
        r["lapsAdded"] = after.liveDrinks.count - before // expect 3
        r["snoozeUntil"] = after.snoozeUntil.map { $0.hhmm } ?? "nil"
        r["plannedCalls"] = after.plannedCalls.count
        r["plannedToday"] = after.plannedCalls.filter { $0.day == Race.snapshot(after, now: Clock.now).day }.map { "\($0.date.hhmm) \($0.cue.rawValue)" }
        let pending = await center.pendingNotificationRequests()
        r["pending"] = pending.count
        r["pendingSample"] = pending.sorted { $0.identifier < $1.identifier }.prefix(4).map { "\($0.identifier) | \($0.content.title) | \($0.content.body) | \($0.content.categoryIdentifier) | sound=\($0.content.sound != nil)" }
        r["categories"] = await center.notificationCategories().map { "\($0.identifier): \($0.actions.map(\.title))" }
        r["inAppGroup"] = PitWall.store.isInAppGroup
        r["health"] = AppServices.shared.health.isAvailable
        let url = PitWall.store.url.deletingLastPathComponent().appendingPathComponent("selftest.json")
        if let data = try? JSONSerialization.data(withJSONObject: r, options: [.prettyPrinted, .sortedKeys]) { try? data.write(to: url) }
    }
    #endif
}
