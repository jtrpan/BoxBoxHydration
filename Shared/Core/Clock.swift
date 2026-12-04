import Foundation

/// "Now" for app-level code. Release builds: the real clock. Debug builds can time-travel for
/// screenshots via the `-clock HH:mm` launch argument (stored in the App Group so widgets agree).
enum Clock {
    static let offset: TimeInterval = {
        #if DEBUG
        let defaults = UserDefaults(suiteName: PitWall.appGroup)
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-clock"), i + 1 < args.count {
            let parts = args[i + 1].split(separator: ":").compactMap { Int($0) }
            if parts.count == 2 {
                let target = Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date())!
                defaults?.set(target.timeIntervalSince(Date()), forKey: "debugClockOffset")
            }
        } else if args.contains("-realclock") {
            defaults?.removeObject(forKey: "debugClockOffset")
        }
        return defaults?.double(forKey: "debugClockOffset") ?? 0
        #else
        return 0
        #endif
    }()

    static var now: Date { Date().addingTimeInterval(offset) }
}
