import Foundation

/// How today's race distance was derived, ready to show the user.
public struct TargetBreakdown: Hashable, Sendable {
    public struct Item: Hashable, Sendable {
        public var label: String
        public var ml: Int
        public var symbol: String
        public var isTraining: Bool
    }

    public var baseMl: Int
    public var items: [Item]
    public var overrideMl: Int?

    public var computedMl: Int { baseMl + items.reduce(0) { $0 + $1.ml } }
    public var totalMl: Int { overrideMl ?? computedMl }
    public var wet: Bool { items.contains(where: \.isTraining) }

    /// "3.25 L = 2.8 L base + 0.45 L swim"
    public func explanation(_ units: Units = .metric) -> String {
        let parts = ["\(Format.litresUnit(baseMl, units)) base"] + items.map { "\(Format.litresUnit($0.ml, units)) \($0.label)" }
        let formula = "\(Format.litresUnit(computedMl, units)) = " + parts.joined(separator: " + ")
        if let o = overrideMl { return "\(Format.litresUnit(o, units)) (manual override; computed \(formula))" }
        return formula
    }
}

/// Pure target calculation. Wellness heuristic, not medical advice.
public enum TargetEngine {
    /// Workouts shorter than this don't count (a walk to the bus isn't a stint).
    public static let minWorkout: TimeInterval = 10 * 60
    /// Sanity cap on the training add-on for one day.
    public static let maxTrainingMl = 2000

    /// Body-weight baseline, rounded to 100 ml: 84 kg × 33 ml/kg = 2772 → 2800 ml.
    public static func baseMl(weightKg: Double, mlPerKg: Double) -> Int {
        Int((weightKg * mlPerKg / 100).rounded()) * 100
    }

    /// Intensity multiplier. Uses active energy when present (≈450 kcal/h = 1.0), else a per-sport
    /// default. Swimming is never discounted below 1.0: you sweat in the pool, you just don't feel it.
    public static func intensity(_ w: Workout) -> Double {
        var f: Double
        if let kcal = w.activeKcal, kcal > 0, w.duration > 0 {
            f = min(max(kcal / (w.duration / 3600) / 450, 0.6), 1.5)
        } else {
            switch w.kind {
            case .swim, .run, .hiit: f = 1.2
            case .cycle, .other: f = 1.0
            case .strength: f = 0.8
            case .walk: f = 0.5
            }
        }
        if w.kind == .swim { f = max(f, 1.0) }
        return f
    }

    /// ~500 ml per hour × intensity, rounded to 50 ml. A 45-min 2 km swim → 450 ml.
    public static func trainingMl(_ w: Workout, mlPerHour: Double = 500) -> Int {
        guard w.duration >= minWorkout else { return 0 }
        let ml = w.duration / 3600 * mlPerHour * intensity(w)
        return Int((ml / 50).rounded()) * 50
    }

    /// Modest heat bump from the day's forecast high.
    public static func heatMl(maxTempC: Double?) -> Int {
        guard let t = maxTempC else { return 0 }
        switch t {
        case ..<25: return 0
        case ..<30: return 250
        case ..<35: return 500
        default: return 750
        }
    }

    public static func compute(settings: Settings, workouts: [Workout], maxTempC: Double? = nil) -> TargetBreakdown {
        let base = baseMl(weightKg: settings.weightKg, mlPerKg: settings.mlPerKg)
        // Group by sport so two swims read "+0.9 L swim", in order of first appearance.
        var order: [Workout.Kind] = []
        var byKind: [Workout.Kind: Int] = [:]
        for w in workouts.sorted(by: { $0.start < $1.start }) {
            let ml = trainingMl(w, mlPerHour: settings.trainingMlPerHour)
            guard ml > 0 else { continue }
            if byKind[w.kind] == nil { order.append(w.kind) }
            byKind[w.kind, default: 0] += ml
        }
        var items: [TargetBreakdown.Item] = []
        var budget = maxTrainingMl
        for k in order {
            let ml = min(byKind[k]!, budget)
            budget -= ml
            if ml > 0 { items.append(.init(label: k.label, ml: ml, symbol: k.symbol, isTraining: true)) }
        }
        if settings.heatEnabled {
            let heat = heatMl(maxTempC: maxTempC)
            if heat > 0 { items.append(.init(label: "heat", ml: heat, symbol: "thermometer.sun.fill", isTraining: false)) }
        }
        let override = settings.targetOverrideMl.flatMap { $0 > 0 ? min(max($0, 500), 8000) : nil }
        return TargetBreakdown(baseMl: base, items: items, overrideMl: override)
    }
}
