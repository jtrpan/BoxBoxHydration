import Foundation
@testable import BoxBoxKit

let berlin = TimeZone(identifier: "Europe/Berlin")!
let newYork = TimeZone(identifier: "America/New_York")!

/// Wall-clock instant in a zone.
func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0, _ tz: TimeZone = berlin) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = tz
    return c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
}

func drink(_ ml: Int, _ date: Date, tz: TimeZone = berlin) -> Drink {
    Drink(ml: ml, date: date, timeZone: tz, tyre: .soft, source: .phone)
}

/// A standard 07:00–22:00 Berlin day with a 3.3 L target.
func curve(day: DayKey = DayKey(2026, 12, 4), target: Int = 3300) -> PaceCurve {
    PaceCurve(window: DayClock().window(of: day, startMin: 7 * 60, endMin: 22 * 60, in: berlin), targetMl: target)
}

func plan(target: Int = 3300, wet: Bool = false) -> DayPlan {
    DayPlan(targetMl: target, windowStartMin: 7 * 60, windowEndMin: 22 * 60, timeZoneID: berlin.identifier, wet: wet, modified: .distantPast)
}

/// Drinks that keep you just ahead of the curve all day: log `size` whenever the curve catches up.
func idealDrinks(_ c: PaceCurve, size: Int = 250) -> [Drink] {
    var out: [Drink] = []
    var intake = 0
    while intake < Int(c.targetMl) {
        let t = c.time(reaching: Double(intake))
        out.append(drink(size, t))
        intake += size
    }
    return out
}
