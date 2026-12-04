import SwiftUI
import UserNotifications
import BackgroundTasks
import BoxBoxKit

@main
struct BoxBoxApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: RaceModel
    @Environment(\.scenePhase) private var phase

    init() {
        #if DEBUG
        Demo.applyLaunchArguments()
        #endif
        // Runs for every launch, including background launches for widget/Siri intents and
        // notification actions, so the side-effect hooks are always installed.
        AppServices.shared.bootstrap()
        _model = State(initialValue: RaceModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(\.livery, model.livery)
                .tint(model.livery.primary)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, new in
            guard new == .active else { return }
            AppServices.shared.foreground()
            model.reload()
        }
        .backgroundTask(.appRefresh(AppServices.refreshTask)) {
            await AppServices.shared.backgroundReplan()
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        AppServices.shared.bootstrap()
        return true
    }

    /// Notification action tapped (possibly while the app was not running; the app is launched in the background).
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        Notifications.handle(action: response.actionIdentifier, callKey: Notifications.key(response.notification), source: .notification)
    }

    /// Pit call while the app is open: show it as a banner with the radio chirp anyway.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

/// App-process services and the side effects that only the app can perform.
@MainActor
final class AppServices {
    static let shared = AppServices()
    static let refreshTask = (Bundle.main.bundleIdentifier ?? "boxbox") + ".replan"

    let health = HealthService()
    let sync = WatchLink()
    private var booted = false

    func bootstrap() {
        guard !booted else { return }
        booted = true
        PitWall.afterChange = { ledger, change in
            Task { @MainActor in AppServices.shared.handle(ledger, change) }
        }
        let s = PitWall.store.read().settings
        Notifications.registerCategories(s.tyres, units: s.units)
        sync.activate()
        health.startObservingWorkouts()
    }

    func handle(_ ledger: Ledger, _ change: PitWall.Change) {
        // Also after .synced: a watch lap makes the phone replan, and the watch needs that new plan.
        // No ping-pong: the watch doesn't push on .synced, and an unchanged merge is dropped.
        sync.push(ledger)
        if case .settings = change { Notifications.registerCategories(ledger.settings.tyres, units: ledger.settings.units) }
        Task { await health.reconcile() }
        LiveStint.update(ledger)
    }

    /// Foreground: pick up the day rollover, refresh workouts, top up the 3-day notification plan.
    func foreground() {
        Task {
            await health.refreshTodaysWorkouts()
            PitWall.mutate(.edited) { _ in }
            await health.reconcile()
        }
        scheduleRefresh()
    }

    func backgroundReplan() async {
        await health.refreshTodaysWorkouts()
        PitWall.mutate(.edited) { _ in }
        scheduleRefresh()
    }

    func scheduleRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: Self.refreshTask)
        req.earliestBeginDate = .now.addingTimeInterval(6 * 3600)
        try? BGTaskScheduler.shared.submit(req)
    }
}
