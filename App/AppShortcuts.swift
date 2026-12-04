import AppIntents

/// Siri / Spotlight / Shortcuts phrases. Every phrase must contain the app name.
struct BoxBoxShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogWaterIntent(),
                    phrases: ["Log water in \(.applicationName)", "Box box in \(.applicationName)", "Pit stop in \(.applicationName)"],
                    shortTitle: "Log Water", systemImageName: "drop.fill")
        AppShortcut(intent: DeltaIntent(),
                    phrases: ["How far behind am I in \(.applicationName)", "Check my delta in \(.applicationName)",
                              "What's my delta in \(.applicationName)"],
                    shortTitle: "Delta to Pace", systemImageName: "gauge.with.needle")
        AppShortcut(intent: LogTyreIntent(),
                    phrases: ["Log a \(\.$tyre) tyre in \(.applicationName)", "Box for \(\.$tyre) tyres in \(.applicationName)"],
                    shortTitle: "Log a Tyre", systemImageName: "circle.circle")
        AppShortcut(intent: LogAmountIntent(),
                    phrases: ["Log a custom amount in \(.applicationName)"],
                    shortTitle: "Log Amount", systemImageName: "dial.medium")
    }

    static let shortcutTileColor: ShortcutTileColor = .orange
}
