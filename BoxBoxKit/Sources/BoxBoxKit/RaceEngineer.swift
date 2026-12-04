import Foundation

/// What the race engineer is talking about.
public enum RadioCue: String, Codable, CaseIterable, Sendable {
    case lightsOut, boxBox, behind, safetyCar, longGap, wetRace
    case pitStopGood, pitStopLegend, lapLogged, purple, chequered, dnf, formation, finished

    /// Notification title for cues that can be pit calls.
    public var title: String {
        switch self {
        case .lightsOut: "LIGHTS OUT"
        case .safetyCar: "SAFETY CAR"
        case .wetRace: "WET RACE"
        case .chequered: "CHEQUERED FLAG"
        default: "BOX, BOX"
        }
    }
}

public enum Tone: String, Codable, Sendable {
    case deadpan, encouraging, sarcastic
}

public struct VoicePack: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let blurb: String
    public let tones: Set<Tone>

    public static let all: [VoicePack] = [
        VoicePack(id: "pitwall", name: "Pit Wall", blurb: "The classic mix. Dry, fair, occasionally cheeky.", tones: [.deadpan, .encouraging, .sarcastic]),
        VoicePack(id: "deadpan", name: "Deadpan", blurb: "Monotone. Efficient. Unbothered.", tones: [.deadpan]),
        VoicePack(id: "hype", name: "Hype Engineer", blurb: "Every stop is the best stop.", tones: [.encouraging]),
        VoicePack(id: "drywit", name: "Dry Wit", blurb: "Sarcasm, delivered with love.", tones: [.sarcastic, .deadpan]),
    ]

    public static func pack(_ id: String) -> VoicePack { all.first { $0.id == id } ?? all[0] }
}

/// Team-radio copy. Lines are picked deterministically (seeded by day + call index) and rotate
/// through the pool, so a day never repeats a line until the pool is exhausted.
public enum RaceEngineer {
    public struct Line: Sendable {
        public let cue: RadioCue
        public let tone: Tone
        public let text: String
    }

    /// Fill `{placeholders}` and pick a line. Unknown placeholders are left as-is so a missing
    /// variable is visible in testing rather than silently blank.
    public static func line(_ cue: RadioCue, pack: String = "pitwall", seed: Int, vars: [String: String] = [:]) -> String {
        let tones = VoicePack.pack(pack).tones
        var pool = lines.filter { $0.cue == cue && tones.contains($0.tone) }
        if pool.isEmpty { pool = lines.filter { $0.cue == cue } }
        let base = Int(stableHash("\(cue.rawValue)|\(pack)|\(seed / 1000)") % UInt64(pool.count))
        let text = pool[(base + seed % 1000) % pool.count].text
        return vars.reduce(text) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }

    /// Seed for the n-th call of a day: same day → same rotation start, consecutive calls → consecutive lines.
    public static func seed(day: DayKey, index: Int) -> Int {
        (day.year * 400 + day.month * 32 + day.day) * 1000 + index
    }

    /// Notification copy for a planned call.
    public static func message(for call: PlannedCall, pack: String, units: Units, extra: [String: String] = [:]) -> (title: String, body: String) {
        var vars = [
            "delta": Format.volume(abs(call.deltaMl), units),
            "deltaSigned": Format.delta(call.deltaMl, units),
            "tyre": call.tyre.name,
            "tyreLower": call.tyre.name.lowercased(),
            "ml": Format.volume(call.ml, units),
            "sector": "Sector \(call.sector + 1)",
            "since": call.since ?? "this morning",
            "sip": Format.volume(min(call.ml, 250), units),
            "every": "20",
        ]
        vars.merge(extra) { $1 }
        return (call.cue.title, line(call.cue, pack: pack, seed: seed(day: call.day, index: call.index), vars: vars))
    }

    /// FNV-1a: stable across launches (Swift's `Hasher` is randomly seeded per process).
    static func stableHash(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return h
    }

    static let lines: [Line] = {
        func l(_ c: RadioCue, _ t: Tone, _ s: String) -> Line { Line(cue: c, tone: t, text: s) }
        return [
            // Lights out (first call of the day)
            l(.lightsOut, .deadpan, "Lights out. Radio check. First stop is due, {tyreLower} tyre."),
            l(.lightsOut, .encouraging, "Morning. Lights out and away we go. Get a {tyre} on early."),
            l(.lightsOut, .deadpan, "Formation lap complete. Box this lap for a {tyre}."),
            l(.lightsOut, .sarcastic, "Engine's cold, driver's dry. Let's fix one of those. {tyre} tyre."),
            l(.lightsOut, .encouraging, "Early stop sets up the whole race. {ml}, when ready."),
            l(.lightsOut, .deadpan, "Grid is clear. Box, box. {tyre}."),
            l(.lightsOut, .sarcastic, "Coffee is not a compound. Box for a {tyre}."),
            l(.lightsOut, .encouraging, "New race, clean sheet. First stop now and we're in control."),

            // Standard pit call
            l(.boxBox, .deadpan, "Box, box. {delta} down on the delta. {tyre} tyres, this lap."),
            l(.boxBox, .deadpan, "Box this lap. Box this lap. {tyre}."),
            l(.boxBox, .deadpan, "Pit window is open. {tyre} tyre, when ready."),
            l(.boxBox, .deadpan, "Box, box. Confirm {tyre}."),
            l(.boxBox, .encouraging, "Good rhythm. Keep it that way: box this lap for a {tyre}."),
            l(.boxBox, .encouraging, "Nice and tidy so far. A quick stop keeps {sector} green."),
            l(.boxBox, .sarcastic, "Gentle reminder: the car runs on water. You are the car. Box."),
            l(.boxBox, .sarcastic, "Strategy says box. Strategy is always right. {tyre}."),
            l(.boxBox, .deadpan, "Pit crew is standing by. They're getting bored."),
            l(.boxBox, .deadpan, "Plan A. Box this lap, {tyre} tyre."),
            l(.boxBox, .encouraging, "We'd like you in this lap. {ml} and straight back out."),
            l(.boxBox, .sarcastic, "The crew has polished the wheel guns twice. Box, please."),
            l(.boxBox, .deadpan, "Stint's getting long. Box, box."),
            l(.boxBox, .encouraging, "Pace is there. Keep the tyres alive: {tyre} now."),

            // Behind (yellow)
            l(.behind, .deadpan, "{sector} is yellow, mate. We need a stop."),
            l(.behind, .deadpan, "Box, box. {delta} down on the delta. {tyre} tyres, this lap."),
            l(.behind, .deadpan, "We're losing time. {delta} behind target pace. Box now."),
            l(.behind, .deadpan, "Delta is red. Repeat, delta is red. Box for {tyre}."),
            l(.behind, .sarcastic, "Interesting strategy. Not ours. Box, please."),
            l(.behind, .sarcastic, "You're running a one-stop on a three-stop day. Box."),
            l(.behind, .encouraging, "Still in this. {delta} to recover; one {tyre} gets most of it back."),
            l(.behind, .deadpan, "{sector} trending yellow. Pit now, {tyre}."),
            l(.behind, .deadpan, "Gap to pace is {delta}. Box, box."),
            l(.behind, .encouraging, "Small stop now and this sector is still green. {tyre}."),
            l(.behind, .sarcastic, "Hydration is not a qualifying-only thing. Box."),

            // Safety Car (well behind; never a chug)
            l(.safetyCar, .deadpan, "Safety Car deployed. Small sips every {every} minutes, no heroics."),
            l(.safetyCar, .deadpan, "Safety Car, Safety Car. {sip} now, then every {every} minutes. We are not chasing it all tonight."),
            l(.safetyCar, .encouraging, "Under the Safety Car. Bank a {sip} sip and we regroup."),
            l(.safetyCar, .deadpan, "Safety Car. Delta {delta}. Sip, don't chug."),
            l(.safetyCar, .sarcastic, "Safety Car is out. No, you may not drink a litre in one go. {sip}."),
            l(.safetyCar, .deadpan, "Hold position. {sip} now. Next sip in {every}."),
            l(.safetyCar, .encouraging, "Keep it calm. Small stops win this. {sip}."),
            l(.safetyCar, .sarcastic, "Race control says: sensible sips only. We agree, sadly."),

            // Long gap since the last lap
            l(.longGap, .deadpan, "We are checking… you have not hydrated since {since}. Box this lap."),
            l(.longGap, .deadpan, "Nothing on the timing screen since {since}. Box, box."),
            l(.longGap, .sarcastic, "Last stop was {since}. The tyres are… well, you're the tyres. Box."),
            l(.longGap, .encouraging, "Long stint since {since}. Let's get you fresh rubber: {tyre}."),
            l(.longGap, .sarcastic, "{since} was a while ago. The pit crew went for lunch. Box."),

            // Wet race (post-workout)
            l(.wetRace, .deadpan, "Wet race conditions detected. Race distance extended by {added}."),
            l(.wetRace, .encouraging, "Strong session. We've added {added}. Get a {tyre} on now."),
            l(.wetRace, .deadpan, "Track is wet. +{added} to race distance. Box when you're dry."),
            l(.wetRace, .sarcastic, "You sweated in a pool. Yes, that counts. +{added}."),
            l(.wetRace, .deadpan, "Conditions changed. New race distance {target}."),

            // Pit stop feedback
            l(.pitStopGood, .deadpan, "Copy. Good stop. {time} seconds."),
            l(.pitStopGood, .deadpan, "Clean stop, {time}. Back out."),
            l(.pitStopGood, .encouraging, "Copy. Great pit stop. {time} seconds."),
            l(.pitStopGood, .sarcastic, "{time} seconds. The crew would like that on their CV."),
            l(.pitStopLegend, .encouraging, "Copy. Great pit stop. {time} seconds. Purple sector."),
            l(.pitStopLegend, .encouraging, "{time}! Legendary stop. The crew is losing it."),
            l(.pitStopLegend, .deadpan, "Sub-two. {time} seconds. Frame that one."),
            l(.pitStopLegend, .sarcastic, "{time} seconds. Show-off. We love it."),

            // In-app acknowledgements
            l(.lapLogged, .deadpan, "Copy, {ml}. Back on track."),
            l(.lapLogged, .deadpan, "Lap logged. Delta now {deltaSigned}."),
            l(.lapLogged, .encouraging, "Copy that. Nice and tidy."),
            l(.lapLogged, .sarcastic, "Logged. The spreadsheet thanks you."),
            l(.lapLogged, .encouraging, "Fresh {tyreLower}s on. Go, go, go."),
            l(.lapLogged, .deadpan, "Good stop. Delta {deltaSigned}."),
            l(.purple, .encouraging, "Purple sector. Keep this up."),
            l(.purple, .deadpan, "Ahead of the curve. Nothing from us."),
            l(.purple, .sarcastic, "Showing off now. We'll allow it."),
            l(.purple, .deadpan, "Delta {deltaSigned}. Pit wall is quiet."),
            l(.chequered, .encouraging, "Chequered flag! That's race distance. Mega job."),
            l(.chequered, .deadpan, "And that's the flag. {target} in the bank."),
            l(.chequered, .deadpan, "Chequered flag. Cool-down lap, normal drinking resumes."),
            l(.chequered, .sarcastic, "Race distance complete. You may now stop looking at us."),
            l(.dnf, .deadpan, "Yesterday was a DNF. Shrug. New race today."),
            l(.dnf, .encouraging, "Didn't finish yesterday. Happens to the best. Lights out again."),
            l(.dnf, .sarcastic, "DNF yesterday. We've deleted the onboard footage. Go again."),
            l(.formation, .deadpan, "Formation lap. Lights out at {start}."),
            l(.formation, .encouraging, "Pit wall is warming up. Race starts {start}."),
            l(.finished, .deadpan, "Race window closed. Don't chase it now; sleep matters more."),
            l(.finished, .encouraging, "That's the window. Small sip if thirsty, otherwise rest up."),
        ]
    }()
}
