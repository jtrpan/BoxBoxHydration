import AppIntents
import BoxBoxKit

// Log intents conform to `LiveActivityIntent`: the system then runs them in the *app's* process
// even when triggered from a widget or Control Center button, so the full pipeline (watch sync,
// HealthKit, Live Activity) runs immediately instead of waiting for the app's next launch.

enum TyreChoice: String, AppEnum {
    case soft, medium, hard

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tyre"
    static let caseDisplayRepresentations: [TyreChoice: DisplayRepresentation] = [
        .soft: DisplayRepresentation(title: "Soft", image: .init(systemName: "circle.circle")),
        .medium: DisplayRepresentation(title: "Medium", image: .init(systemName: "circle.circle")),
        .hard: DisplayRepresentation(title: "Hard", image: .init(systemName: "circle.circle")),
    ]

    var tyre: Tyre {
        switch self {
        case .soft: .soft
        case .medium: .medium
        case .hard: .hard
        }
    }
}

private func confirmation(_ ledger: Ledger, ml: Int) -> IntentDialog {
    let snap = Race.snapshot(ledger, now: Clock.now)
    let u = ledger.settings.units
    if snap.chequered { return IntentDialog(stringLiteral: "Copy, \(Format.volume(ml, u)). Chequered flag! Race distance done.") }
    return IntentDialog(stringLiteral: "Copy, \(Format.volume(ml, u)). Delta now \(Format.delta(snap.deltaMl, u)).")
}

/// "Log water in Box Box" — logs your default tyre.
struct LogWaterIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Log Water"
    static let description = IntentDescription("Log a drink using your default tyre size.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let s = PitWall.store.read().settings
        let ml = s.tyres[s.defaultTyre]
        let (_, ledger) = PitWall.log(ml: ml, tyre: s.defaultTyre, source: .shortcut)
        return .result(dialog: confirmation(ledger, ml: ml))
    }
}

/// "Log a hard tyre in Box Box".
struct LogTyreIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Log a Tyre"
    static let description = IntentDescription("Log a drink using one of your tyre compounds (Soft, Medium, Hard).")

    @Parameter(title: "Tyre", default: .soft)
    var tyre: TyreChoice

    init() {}
    init(_ tyre: TyreChoice) { self.tyre = tyre }

    static var parameterSummary: some ParameterSummary { Summary("Log a \(\.$tyre) tyre") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let ml = PitWall.store.read().settings.tyres[tyre.tyre]
        let (_, ledger) = PitWall.log(ml: ml, tyre: tyre.tyre, source: .shortcut)
        return .result(dialog: confirmation(ledger, ml: ml))
    }
}

/// Custom amount, for Shortcuts automations (e.g. "when I scan my bottle's NFC tag, log 750 ml").
struct LogAmountIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Log Water Amount"
    static let description = IntentDescription("Log a custom amount of water in millilitres.")

    @Parameter(title: "Millilitres", default: 330, inclusiveRange: (10, 1500))
    var ml: Int

    init() {}
    init(ml: Int) { self.ml = ml }

    static var parameterSummary: some ParameterSummary { Summary("Log \(\.$ml) ml of water") }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let s = PitWall.store.read().settings
        let (_, ledger) = PitWall.log(ml: ml, tyre: s.tyres.compound(for: ml), source: .shortcut)
        return .result(value: Race.snapshot(ledger, now: Clock.now).intakeMl, dialog: confirmation(ledger, ml: ml))
    }
}

/// "How far behind am I in Box Box?" Returns the delta in ml (negative = behind).
struct DeltaIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Delta"
    static let description = IntentDescription("How far ahead of or behind today's pace curve you are, in millilitres.")

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let ledger = PitWall.store.read()
        let snap = Race.snapshot(ledger, now: Clock.now)
        let u = ledger.settings.units
        let d = snap.deltaMl
        let status: String
        if snap.chequered {
            status = "Chequered flag already. Race distance done."
        } else if snap.safetyCar, let plan = snap.catchUp {
            status = "Safety Car. \(Format.volume(-d, u)) down. Small sips: \(Format.volume(plan.sipMl, u)) every \(plan.everyMinutes) minutes, no chugging."
        } else if d < -25 {
            status = "You're \(Format.volume(-d, u)) down on the delta. Box this lap."
        } else if d > 25 {
            status = "\(Format.volume(d, u)) ahead of pace. Pit wall is quiet."
        } else {
            status = "Bang on pace."
        }
        let dialog = "\(status) \(Format.volume(snap.intakeMl, u)) of \(Format.volume(snap.targetMl, u)) so far."
        return .result(value: d, dialog: IntentDialog(stringLiteral: dialog))
    }
}

/// Button intent used by widgets and the Control Center control (not shown in Shortcuts).
struct QuickLogIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Quick Log"
    static let isDiscoverable = false

    @Parameter(title: "Millilitres") var ml: Int
    @Parameter(title: "Origin") var origin: String

    init() {}
    init(ml: Int, origin: Source) {
        self.ml = ml
        self.origin = origin.rawValue
    }

    func perform() async throws -> some IntentResult {
        let s = PitWall.store.read().settings
        PitWall.log(ml: ml, tyre: s.tyres.compound(for: ml), source: Source(rawValue: origin) ?? .widget)
        return .result()
    }
}
