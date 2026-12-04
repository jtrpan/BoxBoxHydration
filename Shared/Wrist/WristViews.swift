import SwiftUI
import WidgetKit
import BoxBoxKit

/// Complication / Smart Stack entry on the watch.
struct WristEntry: TimelineEntry {
    let date: Date
    let snapshot: RaceSnapshot
    let settings: Settings
    var relevance: TimelineEntryRelevance?

    var livery: Livery { .named(settings.livery) }
    var units: Units { settings.units }

    static func make(_ ledger: Ledger, at date: Date) -> WristEntry {
        let snap = Race.snapshot(ledger, now: date.addingTimeInterval(Clock.offset))
        // Smart Stack: rise when behind pace or right after a workout; sink when ahead or done.
        var score: Float = 5
        if snap.phase == .racing && !snap.chequered {
            score = snap.safetyCar ? 95 : (snap.flag == .yellow ? 75 : (snap.flag == .green ? 25 : 10))
        }
        if let end = ledger.workouts.map(\.end).max(), (0..<5400).contains(date.addingTimeInterval(Clock.offset).timeIntervalSince(end)) {
            score = max(score, 90)
        }
        return WristEntry(date: date, snapshot: snap, settings: ledger.settings,
                          relevance: TimelineEntryRelevance(score: score, duration: 10 * 60))
    }
}

struct WristComplicationView: View {
    let entry: WristEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular: WristCircular(entry: entry)
        case .accessoryCorner: WristCorner(entry: entry)
        case .accessoryRectangular: WristRectangular(entry: entry)
        default: WristInline(entry: entry)
        }
    }
}

private func shortLitres(_ ml: Int, _ u: Units) -> String {
    u == .metric ? String(format: "%.1f", Double(ml) / 1000) : Format.gauge(ml, u)
}

struct WristCircular: View {
    let entry: WristEntry
    var body: some View {
        let s = entry.snapshot
        Gauge(value: min(s.progress, 1)) {
            Image(systemName: s.safetyCar ? "exclamationmark.triangle.fill" : "drop.fill")
        } currentValueLabel: {
            Text(shortLitres(s.intakeMl, entry.units))
        }
        .gaugeStyle(.accessoryCircular)
        .tint(Gradient(colors: [entry.livery.primary.opacity(0.6), entry.livery.primary]))
        .widgetAccentable()
        .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: entry.units))
    }
}

struct WristCorner: View {
    let entry: WristEntry
    var body: some View {
        let s = entry.snapshot
        Text(Format.delta(s.deltaMl, entry.units).replacingOccurrences(of: " ml", with: ""))
            .font(.system(.title3, design: .rounded).weight(.bold))
            .foregroundStyle(Palette.delta(s.deltaMl, target: s.targetMl))
            .widgetCurvesContent()
            .widgetLabel {
                Gauge(value: min(s.progress, 1)) {
                    Text("L")
                } currentValueLabel: {
                    Text(shortLitres(s.intakeMl, entry.units))
                } minimumValueLabel: {
                    Text("0")
                } maximumValueLabel: {
                    Text(shortLitres(s.targetMl, entry.units))
                }
                .tint(entry.livery.primary)
            }
            .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: entry.units))
    }
}

struct WristRectangular: View {
    let entry: WristEntry
    var body: some View {
        let s = entry.snapshot
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: s.safetyCar ? "exclamationmark.triangle.fill" : "drop.fill")
                    .foregroundStyle(s.safetyCar ? Palette.yellow : entry.livery.primary)
                Text("\(Format.gauge(s.intakeMl, entry.units))/\(Format.litres(s.targetMl))\(entry.units == .metric ? " L" : "")")
                    .font(.headline)
                    .monospacedDigit()
                Spacer(minLength: 0)
                Text(Format.delta(s.deltaMl, entry.units))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.delta(s.deltaMl, target: s.targetMl))
            }
            .widgetAccentable()
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(Palette.flag(s.sectors[safe: i]?.flag))
                        .opacity(s.sectors[safe: i] == .upcoming ? 0.35 : 1)
                        .frame(height: 4)
                }
            }
            Text(s.safetyCar ? "Safety Car · small sips"
                 : s.nextCall.map { "Box, box at \($0.date.hhmm)" } ?? (s.chequered ? "Chequered flag" : "Pit wall quiet"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: entry.units)
                            + ". " + SectorBar.spoken(s.sectors))
    }
}

struct WristInline: View {
    let entry: WristEntry
    var body: some View {
        let s = entry.snapshot
        Text("\(Image(systemName: "drop.fill")) \(Format.delta(s.deltaMl, entry.units))\(s.nextCall.map { " · Box \($0.date.hhmm)" } ?? "")")
    }
}
