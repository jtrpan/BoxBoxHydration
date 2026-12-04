import Foundation

/// Cumulative "where you should be" curve across the active window.
///
/// Drinking rate falls linearly from the start of the window to the end: with `taper` = 0.6 the
/// last minute's rate is 40 % of the first minute's. That front-loads the morning and winds down
/// before bed. Normalised cumulative fraction for x ∈ [0, 1]:
///
///     F(x) = (x − k·x²/2) / (1 − k/2)
///
/// With k = 0.6 the sectors (thirds of the window) carry ≈ 43 % / 33 % / 24 % of the distance.
public struct PaceCurve: Sendable, Hashable {
    public static let defaultTaper = 0.6

    public let start: Date
    public let end: Date
    public let targetMl: Double
    public let taper: Double

    public init(window: Range<Date>, targetMl: Int, taper: Double = PaceCurve.defaultTaper) {
        start = window.lowerBound
        end = max(window.upperBound, window.lowerBound.addingTimeInterval(60))
        self.targetMl = Double(targetMl)
        self.taper = min(max(taper, 0), 0.95)
    }

    public var length: TimeInterval { end.timeIntervalSince(start) }

    /// Normalised fraction F(x) for x ∈ [0, 1].
    public func fraction(x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return (x - taper * x * x / 2) / (1 - taper / 2)
    }

    public func fraction(at t: Date) -> Double { fraction(x: t.timeIntervalSince(start) / length) }

    public func expected(at t: Date) -> Double { fraction(at: t) * targetMl }

    /// Inverse of `expected`: the instant the curve reaches `ml` (clamped to the window).
    public func time(reaching ml: Double) -> Date {
        let f = min(max(ml / max(targetMl, 1), 0), 1)
        let x: Double
        if taper < 1e-9 {
            x = f
        } else {
            // Solve (k/2)x² − x + f(1 − k/2) = 0 for the root in [0, 1].
            let disc = max(0, 1 - 2 * taper * f * (1 - taper / 2))
            x = (1 - disc.squareRoot()) / taper
        }
        return start.addingTimeInterval(min(max(x, 0), 1) * length)
    }

    /// Sector boundaries: three equal thirds of the window (morning / afternoon / evening).
    public var sectors: [Range<Date>] {
        (0..<3).map { i in
            start.addingTimeInterval(length * Double(i) / 3) ..< start.addingTimeInterval(length * Double(i + 1) / 3)
        }
    }

    /// 0, 1 or 2 inside the window; nil before or after it.
    public func sector(at t: Date) -> Int? {
        guard t >= start, t < end else { return nil }
        return min(2, Int(t.timeIntervalSince(start) / length * 3))
    }
}
