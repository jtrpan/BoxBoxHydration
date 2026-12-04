import ActivityKit
import Foundation
import BoxBoxKit

/// Starts, updates and ends the stint Live Activity. Local updates only (no push server), so it
/// refreshes whenever the app process runs: every log from any surface (log intents run in-app),
/// notification actions, watch syncs, and foreground. The countdown itself is a self-updating timer.
enum LiveStint {
    static func update(_ ledger: Ledger) {
        let snap = Race.snapshot(ledger, now: Clock.now)
        let wanted = ledger.settings.liveActivity && snap.phase == .racing && !snap.chequered
        let state = StintAttributes.state(snap, imperial: ledger.settings.imperial, softMl: ledger.settings.tyres.soft)
        let stale = snap.nextCall?.date.addingTimeInterval(30 * 60) ?? snap.curve.end
        let content = ActivityContent(state: state, staleDate: stale, relevanceScore: snap.safetyCar ? 90 : 50)
        Task {
            let running = Activity<StintAttributes>.activities
            guard wanted else {
                for a in running { await a.end(content, dismissalPolicy: .immediate) }
                return
            }
            if let a = running.first {
                await a.update(content)
            } else if ActivityAuthorizationInfo().areActivitiesEnabled {
                _ = try? Activity.request(attributes: StintAttributes(liveryID: ledger.settings.livery), content: content)
            }
        }
    }
}
