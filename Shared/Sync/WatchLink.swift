import Foundation
import WatchConnectivity
import BoxBoxKit

/// Phone ↔ watch sync over WatchConnectivity (same code on both sides). See README.md › Decisions D5.
///
/// Every change is sent three ways, all carrying the same idempotent payload (last 3 days):
///  - `transferUserInfo`: queued and guaranteed, survives the other side being offline or asleep;
///  - `updateApplicationContext`: latest-state snapshot, self-heals anything missed;
///  - `sendMessage` when reachable: instant, and from the watch it wakes the iPhone app so the
///    phone replans its pit calls within seconds of a wrist log.
/// The receiver merges per-UUID last-writer-wins, so duplicates can never double count.
final class WatchLink: NSObject, WCSessionDelegate, @unchecked Sendable {
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    func activate() {
        guard let s = session else { return }
        s.delegate = self
        s.activate()
    }

    func push(_ ledger: Ledger) {
        guard let s = session, s.activationState == .activated else { return }
        #if os(iOS)
        guard s.isPaired, s.isWatchAppInstalled else { return }
        #endif
        let data = ledger.payload(now: Clock.now, days: 3).encoded()
        let message: [String: Any] = ["p": data]
        s.transferUserInfo(message)
        try? s.updateApplicationContext(["p": data, "t": Clock.now.timeIntervalSince1970])
        if s.isReachable {
            s.sendMessage(message, replyHandler: nil, errorHandler: nil)
        }
    }

    // MARK: Receive

    private func receive(_ dict: [String: Any]) {
        guard let data = dict["p"] as? Data, let payload = SyncPayload.decode(data) else { return }
        var probe = PitWall.store.read()
        guard probe.merge(payload) else { return } // nothing new: don't churn widgets or notifications
        PitWall.mutate(.synced) { $0.merge(payload) }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        receive(session.receivedApplicationContext)
        push(PitWall.store.read()) // flush anything logged while we were apart
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { receive(userInfo) }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) { receive(applicationContext) }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { receive(message) }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() } // watch switched
    func sessionWatchStateDidChange(_ session: WCSession) {
        if session.isWatchAppInstalled { push(PitWall.store.read()) }
    }
    #endif
}
