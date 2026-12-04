import Foundation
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
        if let i = args.firstIndex(of: "-livery"), i + 1 < args.count {
            let id = args[i + 1]
            PitWall.store.update { $0.settings.livery = id; $0.settings.modified = Clock.now }
        }
    }
    #endif
}
