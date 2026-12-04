import SwiftUI
import WatchKit
import WatchConnectivity
import UserNotifications
import BoxBoxKit

@main
struct BoxBoxWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @State private var model: RaceModel

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { DemoData.seed() }
        #endif
        WatchDelegate.installHooks()
        _model = State(initialValue: RaceModel())
    }

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environment(model)
                .environment(\.livery, model.livery)
                .tint(model.livery.primary)
        }
        .backgroundTask(.watchConnectivity) {
            // Woken to receive a phone change: give WatchConnectivity time to deliver, then refresh complications.
            await WatchDelegate.drainConnectivity()
        }

        WKNotificationScene(controller: PitCallController.self, category: Notifications.category)
    }
}

final class WatchDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    static let link = WatchLink()

    static func installHooks() {
        PitWall.afterChange = { ledger, change in
            if case .synced = change { return }
            link.push(ledger)
        }
    }

    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        Self.link.activate()
        let s = PitWall.store.read().settings
        Notifications.registerCategories(s.tyres, units: s.units)
    }

    static func drainConnectivity() async {
        link.activate()
        for _ in 0..<20 where WCSession.default.hasContentPending {
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// "+250 ml" tapped on the wrist. Logged here (works offline) and synced. The lap's id is derived
    /// from the notification, so if the phone also processes this tap the merge keeps one lap.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        Notifications.handle(action: response.actionIdentifier, requestID: response.notification.request.identifier,
                             deliveredAt: response.notification.date, source: .watch)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        await MainActor.run { PitHaptics.boxBox() }
        return [.banner, .sound, .list]
    }
}

/// The pit-call wrist pattern: two quick taps ("box, box"), a beat, then a firm one.
/// Distinct from the system's single notification tap, so you know it's the pit wall without looking.
@MainActor
enum PitHaptics {
    static func boxBox() {
        let device = WKInterfaceDevice.current()
        device.play(.directionUp)
        Task {
            try? await Task.sleep(for: .milliseconds(210))
            device.play(.directionUp)
            try? await Task.sleep(for: .milliseconds(480))
            device.play(.notification)
        }
    }
}

/// Custom long-look for pit calls: radio styling plus the "box, box" haptic when it appears.
final class PitCallController: WKUserNotificationHostingController<PitCallView> {
    private var title = "BOX, BOX"
    private var message = ""

    override var body: PitCallView { PitCallView(title: title, message: message) }

    override func didReceive(_ notification: UNNotification) {
        title = notification.request.content.title
        message = notification.request.content.body
        PitHaptics.boxBox()
    }
}

struct PitCallView: View {
    let title: String
    let message: String

    var body: some View {
        let livery = Livery.named(PitWall.store.read().settings.livery)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .foregroundStyle(livery.primary)
                    .symbolEffect(.variableColor.iterative, options: .repeat(3))
                Text(title).font(.race(.headline, .black)).foregroundStyle(livery.primary)
            }
            Text(message).font(.race(.body, .semibold)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
