import Foundation

/// A calendar day as the user experiences it (after applying the rollover hour).
/// Stored as "YYYY-MM-DD" so it sorts lexicographically and reads well in JSON/CSV.
public struct DayKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        // Normalise overflow (e.g. day 32) through the Gregorian calendar.
        let d = DayKey.utc.date(from: DateComponents(year: year, month: month, day: day))!
        let c = DayKey.utc.dateComponents([.year, .month, .day], from: d)
        self.year = c.year!
        self.month = c.month!
        self.day = c.day!
    }

    public init?(_ string: String) {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(parts[0], parts[1], parts[2])
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public func adding(days n: Int) -> DayKey { DayKey(year, month, day + n) }

    /// Whole days from `self` to `other` (positive if `other` is later).
    public func days(to other: DayKey) -> Int {
        DayKey.utc.dateComponents([.day], from: noonUTC, to: other.noonUTC).day ?? 0
    }

    /// ISO week identifier (Monday-start), used for the weekly streak freeze.
    public var isoWeek: Int {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: noonUTC)
        return c.yearForWeekOfYear! * 100 + c.weekOfYear!
    }

    /// 1 = Monday … 7 = Sunday.
    public var weekday: Int {
        let w = DayKey.utc.component(.weekday, from: noonUTC) // 1 = Sunday
        return (w + 5) % 7 + 1
    }

    public static func < (a: DayKey, b: DayKey) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    public init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let k = DayKey(s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad day \(s)"))
        }
        self = k
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }

    var noonUTC: Date { DayKey.utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }

    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
}

/// Maps instants to race days. A day runs from `rolloverHour` local wall-clock time to the same
/// wall-clock time the next day, so DST days are 23 h / 25 h and late nights belong to the day before.
public struct DayClock: Sendable, Hashable {
    public var rolloverHour: Int

    public init(rolloverHour: Int = 3) {
        self.rolloverHour = min(max(rolloverHour, 0), 6)
    }

    public func calendar(_ tz: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        return c
    }

    public func dayKey(for date: Date, in tz: TimeZone) -> DayKey {
        let c = calendar(tz).dateComponents([.year, .month, .day, .hour], from: date)
        let key = DayKey(c.year!, c.month!, c.day!)
        return c.hour! < rolloverHour ? key.adding(days: -1) : key
    }

    public func dayKey(for drink: Drink) -> DayKey { dayKey(for: drink.date, in: drink.timeZone) }

    /// The instant at wall-clock `minutes` after local midnight of `key`. Minutes ≥ 1440 spill into the next date.
    public func date(_ key: DayKey, minutes: Int, in tz: TimeZone) -> Date {
        let day = key.adding(days: minutes / 1440)
        let m = minutes % 1440
        let comps = DateComponents(year: day.year, month: day.month, day: day.day, hour: m / 60, minute: m % 60)
        return calendar(tz).date(from: comps)!
    }

    public func bounds(of key: DayKey, in tz: TimeZone) -> Range<Date> {
        date(key, minutes: rolloverHour * 60, in: tz) ..< date(key.adding(days: 1), minutes: rolloverHour * 60, in: tz)
    }

    /// Active (drinking) window for a day. An end ≤ start means the window crosses midnight.
    public func window(of key: DayKey, startMin: Int, endMin: Int, in tz: TimeZone) -> Range<Date> {
        let end = endMin <= startMin ? endMin + 1440 : endMin
        return date(key, minutes: startMin, in: tz) ..< date(key, minutes: end, in: tz)
    }
}
