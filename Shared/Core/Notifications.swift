import Foundation
import BoxBoxKit
import UserNotifications

/// Pit-call notifications. The iPhone is the only scheduler (the watch gets them mirrored),
/// so nobody gets buzzed twice for the same call.
enum Notifications {
    static let category = "PIT_CALL"
    static let prefix = "pit-"
    static let snoozeMinutes = 20

    enum Action: String {
        case soft = "LOG_SOFT"
        case medium = "LOG_MEDIUM"
        case snooze = "SNOOZE"
    }

    static func registerCategories(_ tyres: TyreSizes, units: Units) {
        let soft = UNNotificationAction(identifier: Action.soft.rawValue, title: "+\(Format.volume(tyres.soft, units))",
                                        options: [], icon: UNNotificationActionIcon(systemImageName: "drop.fill"))
        let medium = UNNotificationAction(identifier: Action.medium.rawValue, title: "+\(Format.volume(tyres.medium, units))",
                                          options: [], icon: UNNotificationActionIcon(systemImageName: "drop.fill"))
        let snooze = UNNotificationAction(identifier: Action.snooze.rawValue, title: "Snooze \(snoozeMinutes) min",
                                          options: [], icon: UNNotificationActionIcon(systemImageName: "zzz"))
        let cat = UNNotificationCategory(identifier: category, actions: [soft, medium, snooze], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat])
    }

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    #if os(iOS)
    /// Make the pending set match `ledger.plannedCalls`. Identifiers are deterministic
    /// ("pit-<day>-<n>"), so re-adding replaces in place and overlapping calls can't duplicate.
    static func schedule(_ ledger: Ledger) {
        let center = UNUserNotificationCenter.current()
        let now = Clock.now
        let wanted = ledger.settings.remindersOn ? ledger.plannedCalls.filter { $0.date > now } : []
        let wantedIDs = Set(wanted.map(\.id))
        center.getPendingNotificationRequests { pending in
            let stale = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !wantedIDs.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            for call in wanted {
                center.add(request(for: call, ledger: ledger, now: now))
            }
        }
    }

    static func request(for call: PlannedCall, ledger: Ledger, now: Date) -> UNNotificationRequest {
        let s = ledger.settings
        let target = ledger.days[call.day.description]?.targetMl ?? TargetEngine.compute(settings: s, workouts: []).totalMl
        let (title, body) = RaceEngineer.message(for: call, pack: s.voice, units: s.units,
                                                 extra: ["target": Format.volume(target, s.units)])
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.threadIdentifier = "pitwall"
        content.sound = UNNotificationSound(named: UNNotificationSoundName("radio.caf"))
        content.interruptionLevel = s.timeSensitive ? .timeSensitive : .active
        content.relevanceScore = call.cue == .safetyCar ? 0.9 : 0.6
        // "fire" makes each call unique: ids repeat across replans ("pit-<day>-0" is usually the next call).
        content.userInfo = ["day": call.day.description, "cue": call.cue.rawValue, "fire": Int(call.date.timeIntervalSince1970)]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, call.date.timeIntervalSince(now)), repeats: false)
        return UNNotificationRequest(identifier: call.id, content: content, trigger: trigger)
    }

    /// Fires a sample pit call in 5 seconds (lock the phone to see it on the watch).
    static func sendTest(_ ledger: Ledger) {
        let snap = Race.snapshot(ledger, now: Clock.now)
        let call = PlannedCall(id: "test-\(Int(Clock.now.timeIntervalSince1970))", date: Clock.now.addingTimeInterval(5), cue: .behind,
                               deltaMl: min(snap.deltaMl, -320), tyre: .soft, ml: ledger.settings.tyres.soft,
                               sector: snap.currentSector ?? 1, day: snap.day, index: Int.random(in: 0..<50))
        UNUserNotificationCenter.current().add(request(for: call, ledger: ledger, now: Clock.now))
    }

    /// One-off "wet race" call shortly after a workout.
    static func scheduleWetRace(addedMl: Int, ledger: Ledger, after delay: TimeInterval = 10 * 60) {
        let s = ledger.settings
        let snap = Race.snapshot(ledger, now: Clock.now)
        let call = PlannedCall(id: "wet-\(snap.day)-\(addedMl)", date: Clock.now.addingTimeInterval(delay), cue: .wetRace,
                               deltaMl: snap.deltaMl, tyre: .medium, ml: s.tyres.medium, sector: snap.currentSector ?? 0,
                               day: snap.day, index: Int(Clock.now.timeIntervalSince1970) % 1000)
        let req = request(for: call, ledger: ledger, now: Clock.now)
        let content = req.content.mutableCopy() as! UNMutableNotificationContent
        content.body = RaceEngineer.line(.wetRace, pack: s.voice, seed: call.index, vars: [
            "added": Format.volume(addedMl, s.units), "tyre": call.tyre.name,
            "target": Format.volume(snap.targetMl, s.units),
        ])
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: call.id, content: content, trigger: req.trigger))
    }

    #endif

    /// Identity of one delivered pit call, the same on the phone and the watch.
    static func key(_ n: UNNotification) -> String {
        let fire = n.request.content.userInfo["fire"] as? Int ?? Int(n.date.timeIntervalSince1970 / 60)
        return "\(n.request.identifier)|\(fire)"
    }

    /// Handle a tapped action (iPhone or watch). `callKey` comes from `key(_:)`. Returns true if it logged something.
    @discardableResult
    static func handle(action: String, callKey: String, source: Source) -> Bool {
        let ledger = PitWall.store.read()
        let tyres = ledger.settings.tyres
        switch Action(rawValue: action) {
        case .soft, .medium:
            let tyre: Tyre = action == Action.soft.rawValue ? .soft : .medium
            // Deterministic id: if both the phone and the watch see this tap, it lands once.
            PitWall.log(ml: tyres[tyre], tyre: tyre, source: source, at: Clock.now,
                        id: PitWall.deterministicID("\(callKey)|\(action)"))
            return true
        case .snooze:
            PitWall.mutate { $0.snoozeUntil = Clock.now.addingTimeInterval(TimeInterval(snoozeMinutes * 60)) }
            return false
        case nil:
            return false
        }
    }
}
