import Foundation

public enum Units: String, Codable, Sendable {
    case metric, imperial
}

/// Volume and delta formatting shared by every surface. Deltas use a true minus sign (−).
public enum Format {
    public static let mlPerFlOz = 29.5735

    /// "1.42 L", "2.8 L", "850 ml" (metric) or "48 fl oz" (imperial).
    public static func volume(_ ml: Int, _ units: Units = .metric) -> String {
        switch units {
        case .imperial:
            return "\(Int((Double(ml) / mlPerFlOz).rounded())) fl oz"
        case .metric:
            return abs(ml) >= 1000 ? "\(litres(ml)) L" : "\(ml) ml"
        }
    }

    /// Litres without unit, up to two decimals, trailing zeros trimmed: 2800 → "2.8", 3250 → "3.25".
    public static func litres(_ ml: Int) -> String {
        let s = String(format: "%.2f", Double(ml) / 1000)
        var t = s
        while t.hasSuffix("0") { t.removeLast() }
        if t.hasSuffix(".") { t.removeLast() }
        return t
    }

    /// Big gauge numeral: always two decimals in litres ("2.00", "1.42"), whole fl oz in imperial.
    public static func gauge(_ ml: Int, _ units: Units = .metric) -> String {
        units == .imperial ? "\(Int((Double(ml) / mlPerFlOz).rounded()))" : String(format: "%.2f", Double(ml) / 1000)
    }

    /// Litres with a unit, always in L ("0.45 L") — for derivation strings where mixing ml/L reads badly.
    public static func litresUnit(_ ml: Int, _ units: Units = .metric) -> String {
        units == .imperial ? volume(ml, units) : "\(litres(ml)) L"
    }

    /// Signed small-unit delta: "−320 ml", "+150 ml", "±0 ml".
    public static func delta(_ ml: Int, _ units: Units = .metric) -> String {
        let magnitude: String
        switch units {
        case .metric: magnitude = "\(abs(ml)) ml"
        case .imperial: magnitude = "\(Int((Double(abs(ml)) / mlPerFlOz).rounded())) fl oz"
        }
        if ml == 0 { return "±\(magnitude)" }
        return (ml < 0 ? "−" : "+") + magnitude
    }

    /// Spoken form for VoiceOver: "1.4 of 3.3 litres, 300 millilitres behind pace".
    public static func spokenProgress(intake: Int, target: Int, delta: Int, units: Units = .metric) -> String {
        func spoken(_ ml: Int) -> String {
            units == .imperial ? "\(Int((Double(ml) / mlPerFlOz).rounded())) fluid ounces" : "\(ml) millilitres"
        }
        let head: String = units == .imperial
            ? "\(Int((Double(intake) / mlPerFlOz).rounded())) of \(Int((Double(target) / mlPerFlOz).rounded())) fluid ounces"
            : "\(String(format: "%.1f", Double(intake) / 1000)) of \(String(format: "%.1f", Double(target) / 1000)) litres"
        if abs(delta) < 25 { return "\(head), on pace" }
        return "\(head), \(spoken(abs(delta))) \(delta < 0 ? "behind" : "ahead of") pace"
    }

    /// "1:07:12" or "47:12" gap between laps.
    public static func gap(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// "25m", "1h 10m".
    public static func shortDuration(_ seconds: TimeInterval) -> String {
        let m = max(0, Int((seconds / 60).rounded()))
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }

    /// Pit-stop time, e.g. "2.1s".
    public static func pitStop(_ seconds: Double) -> String { String(format: "%.1fs", seconds) }
}
