import Foundation

// MARK: - Achievements

public struct Achievement: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let symbol: String
    /// Day it was first earned, nil if still locked.
    public var earned: DayKey?
    /// 0…1 toward unlocking.
    public var progress: Double
}

/// Everything the trophy cabinet needs, already computed.
public struct CareerStats: Sendable {
    public var results: [RaceResult]   // completed days, oldest first
    public var totalLaps: Int
    public var bestStreak: Int
    public var careerPoints: Int { results.reduce(0) { $0 + $1.points } }

    public init(results: [RaceResult], totalLaps: Int, bestStreak: Int) {
        self.results = results.sorted { $0.day < $1.day }
        self.totalLaps = totalLaps
        self.bestStreak = bestStreak
    }
}

public enum Trophies {
    public static func evaluate(_ s: CareerStats) -> [Achievement] {
        let r = s.results

        /// First day the running count of matching results reaches `n`.
        func nth(_ n: Int, _ match: (RaceResult) -> Bool) -> (DayKey?, Double) {
            var c = 0
            for x in r where match(x) {
                c += 1
                if c == n { return (x.day, 1) }
            }
            return (nil, Double(c) / Double(n))
        }
        /// First day a run of `n` consecutive (calendar-adjacent) matching results completes.
        func run(_ n: Int, _ match: (RaceResult) -> Bool) -> (DayKey?, Double) {
            var c = 0, best = 0
            var prev: DayKey?
            for x in r {
                if match(x) {
                    c = (prev.map { $0.adding(days: 1) == x.day } ?? false) && c > 0 ? c + 1 : 1
                    best = max(best, c)
                    if c == n { return (x.day, 1) }
                } else {
                    c = 0
                }
                prev = x.day
            }
            return (nil, Double(best) / Double(n))
        }

        // "No Safety Car": a completed calendar-month season, ≥ 20 races, none with the Safety Car out.
        var noSC: (DayKey?, Double) = (nil, 0)
        for season in Seasons.group(r) {
            let clean = season.results.filter { $0.classified && !$0.safetyCar }.count
            let complete = season.results.count >= 20 && season.results.allSatisfy { !$0.safetyCar }
            if complete, noSC.0 == nil { noSC = (season.results.last!.day, 1) }
            if noSC.0 == nil { noSC.1 = max(noSC.1, Double(clean) / 28) }
        }
        var champion: (DayKey?, Double) = (nil, 0)
        for season in Seasons.group(r) {
            if season.points >= 300, champion.0 == nil { champion = (season.results.last!.day, 1) }
            if champion.0 == nil { champion.1 = max(champion.1, Double(season.points) / 300) }
        }
        let streakDay: DayKey? = s.bestStreak >= 30 ? r.last(where: \.chequered)?.day : nil

        func a(_ id: String, _ name: String, _ detail: String, _ symbol: String, _ v: (DayKey?, Double)) -> Achievement {
            Achievement(id: id, name: name, detail: detail, symbol: symbol, earned: v.0, progress: min(1, v.1))
        }
        return [
            a("first_lap", "Lights Out", "Log your first lap.", "light.beacon.max.fill",
              s.totalLaps > 0 ? (r.first?.day ?? DayKey(2000, 1, 1), 1) : (nil, 0)),
            a("first_flag", "Chequered Flag", "Complete race distance for the first time.", "flag.checkered", nth(1, \.chequered)),
            a("podium", "Podium Finish", "Finish P3 or better.", "trophy.fill", nth(1, \.podium)),
            a("winner", "Race Winner", "Take a P1.", "medal.fill", nth(1) { $0.position == 1 }),
            a("grand_chelem", "Grand Chelem", "P1 with all three sectors purple.", "crown.fill",
              nth(1) { $0.position == 1 && $0.purpleSectors == 3 }),
            a("hat_trick", "Hat-Trick", "Three P1s in a row.", "3.circle.fill", run(3) { $0.position == 1 }),
            a("metronome", "Metronome", "Seven straight races in the top five.", "metronome.fill", run(7) { ($0.position ?? 99) <= 5 }),
            a("wet_master", "Wet Weather Master", "Hit race distance on 5 wet races.", "cloud.heavyrain.fill",
              nth(5) { $0.wet && $0.chequered }),
            a("iron_man", "Iron Man", "A 30-race chequered-flag streak.", "bolt.heart.fill",
              (streakDay, Double(s.bestStreak) / 30)),
            a("no_safety_car", "No Safety Car", "A full month without the Safety Car.", "shield.checkered", noSC),
            a("pit_crew", "Pit Crew of the Year", "A sub-2-second pit stop.", "stopwatch.fill",
              nth(1) { ($0.fastestPitStop ?? 99) < PitStop.legendary }),
            a("purple_patch", "Purple Patch", "25 purple sectors.", "sparkles", {
                var c = 0
                for x in r {
                    c += x.purpleSectors
                    if c >= 25 { return (x.day, 1) }
                }
                return (nil, Double(c) / 25)
            }()),
            a("centurion", "Centurion", "Log 100 laps.", "number.circle.fill",
              s.totalLaps >= 100 ? (r.last?.day ?? DayKey(2000, 1, 1), 1) : (nil, Double(s.totalLaps) / 100)),
            a("champion", "Season Champion", "Score 300 points in one season.", "star.circle.fill", champion),
        ]
    }
}

// MARK: - Garage

/// Unlocks are milestones on career points, never a currency: nothing is spent, nothing expires.
public struct Unlockable: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case livery, helmet, voice, icon

        public var title: String {
            switch self {
            case .livery: "Liveries"
            case .helmet: "Helmets"
            case .voice: "Engineer voice"
            case .icon: "App icons"
            }
        }
    }

    public let id: String
    public let kind: Kind
    public let name: String
    public let points: Int

    public func unlocked(careerPoints: Int) -> Bool { careerPoints >= points }
}

public enum Garage {
    public static let all: [Unlockable] = [
        .init(id: "verde", kind: .livery, name: "Verde Papaya", points: 0),
        .init(id: "neon", kind: .livery, name: "Midnight Neon", points: 0),
        .init(id: "glacier", kind: .livery, name: "Glacier", points: 150),
        .init(id: "crimson", kind: .livery, name: "Crimson Ghost", points: 1500),
        .init(id: "stripe", kind: .helmet, name: "Classic Stripe", points: 0),
        .init(id: "chevron", kind: .helmet, name: "Chevron", points: 100),
        .init(id: "halo", kind: .helmet, name: "Halo Star", points: 400),
        .init(id: "chequer", kind: .helmet, name: "Chequer", points: 1200),
        .init(id: "pitwall", kind: .voice, name: "Pit Wall", points: 0),
        .init(id: "deadpan", kind: .voice, name: "Deadpan", points: 50),
        .init(id: "hype", kind: .voice, name: "Hype Engineer", points: 200),
        .init(id: "drywit", kind: .voice, name: "Dry Wit", points: 600),
        .init(id: "default", kind: .icon, name: "Verde Papaya", points: 0),
        .init(id: "neon", kind: .icon, name: "Midnight Neon", points: 75),
        .init(id: "glacier", kind: .icon, name: "Glacier", points: 300),
        .init(id: "crimson", kind: .icon, name: "Crimson Ghost", points: 1500),
    ]

    public static func items(_ kind: Unlockable.Kind) -> [Unlockable] { all.filter { $0.kind == kind } }

    /// The next thing to unlock, for the "next unlock at N pts" teaser.
    public static func next(careerPoints: Int) -> Unlockable? {
        all.filter { $0.points > careerPoints }.min { $0.points < $1.points }
    }
}
