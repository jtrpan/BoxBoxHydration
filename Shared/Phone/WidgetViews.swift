import SwiftUI
import WidgetKit
import AppIntents
import BoxBoxKit

/// One widget timeline entry: a full race snapshot at `date`.
struct RaceEntry: TimelineEntry {
    let date: Date
    let snapshot: RaceSnapshot
    let settings: Settings
    var relevance: TimelineEntryRelevance?

    var livery: Livery { .named(settings.livery) }
    var units: Units { settings.units }

    static func make(_ ledger: Ledger, at date: Date) -> RaceEntry {
        let snap = Race.snapshot(ledger, now: date.addingTimeInterval(Clock.offset))
        // Smart Stack: surface when behind, or right after a workout, stay low when ahead/done.
        var score: Float = 10
        if snap.phase == .racing && !snap.chequered {
            score = snap.safetyCar ? 90 : (snap.flag == .yellow ? 70 : (snap.flag == .green ? 30 : 15))
        }
        if let w = ledger.workouts.map(\.end).max(), (0..<5400).contains(date.timeIntervalSince(w)) { score = max(score, 85) }
        return RaceEntry(date: date, snapshot: snap, settings: ledger.settings,
                         relevance: TimelineEntryRelevance(score: score, duration: 15 * 60))
    }

    /// Fake-but-plausible entry for the widget gallery placeholder.
    static var preview: RaceEntry {
        var l = Ledger()
        let now = Clock.now
        let day = l.settings.clock.dayKey(for: now, in: .current)
        let curve = PaceCurve(window: l.settings.clock.window(of: day, startMin: 7 * 60, endMin: 22 * 60, in: .current), targetMl: 3300)
        var t = curve.start.addingTimeInterval(1800)
        while t < now, Double(l.liveDrinks.reduce(0) { $0 + $1.ml }) < curve.expected(at: now) - 300 {
            l.log(ml: 250, tyre: .soft, source: .phone, at: t)
            t = t.addingTimeInterval(55 * 60)
        }
        return make(l, at: now.addingTimeInterval(-Clock.offset))
    }
}

// MARK: - Family router

struct RaceWidgetView: View {
    let entry: RaceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .systemSmall: SmallRaceView(entry: entry)
            case .systemMedium: MediumRaceView(entry: entry)
            case .systemLarge, .systemExtraLarge: LargeRaceView(entry: entry)
            case .accessoryCircular: CircularRaceView(entry: entry)
            case .accessoryRectangular: RectangularRaceView(entry: entry)
            case .accessoryInline: InlineRaceView(entry: entry)
            default: SmallRaceView(entry: entry)
            }
        }
        .environment(\.livery, entry.livery)
        .containerBackground(for: .widget) { WidgetBackdrop(livery: entry.livery) }
    }
}

struct WidgetBackdrop: View {
    let livery: Livery
    var body: some View {
        ZStack {
            LinearGradient(colors: [livery.surface, livery.background], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [livery.primary.opacity(0.22), .clear], center: .topLeading, startRadius: 0, endRadius: 220)
        }
    }
}

// MARK: - Shared bits

extension RaceSnapshot {
    /// "BOX 14:35", "QUIET", "FLAG" for the pit-call slot.
    var pitCallLabel: String {
        if chequered { return "FLAG" }
        if let c = nextCall { return "BOX \(c.date.hhmm)" }
        return phase == .finished ? "DONE" : "QUIET"
    }
}


private struct LitresLabel: View {
    let entry: RaceEntry
    var size: CGFloat
    var body: some View {
        VStack(spacing: -2) {
            Text(Format.gauge(entry.snapshot.intakeMl, entry.units))
                .font(.telemetry(size))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
            Text(entry.units == .metric ? "/ \(Format.litres(entry.snapshot.targetMl)) L" : "/ \(Format.volume(entry.snapshot.targetMl, .imperial))")
                .font(.race(.caption2, .bold))
                .foregroundStyle(Palette.dim)
        }
    }
}

/// One-tap log button that runs `QuickLogIntent` without opening the app.
struct WidgetLogButton: View {
    let tyre: Tyre
    let ml: Int
    let units: Units
    var compact = false

    var body: some View {
        Button(intent: QuickLogIntent(ml: ml, origin: .widget)) {
            HStack(spacing: 4) {
                Circle().strokeBorder(Palette.tyre(tyre), lineWidth: 2.5).frame(width: 12, height: 12)
                Text("+\(units == .metric ? "\(ml)" : Format.volume(ml, units))")
                    .font(.race(compact ? .caption : .footnote, .heavy))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(Palette.tyre(tyre).opacity(0.18), in: .capsule)
            .overlay { Capsule().strokeBorder(Palette.tyre(tyre).opacity(0.5), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(Format.volume(ml, units))")
    }
}

// MARK: - Home Screen

struct SmallRaceView: View {
    let entry: RaceEntry
    var body: some View {
        let s = entry.snapshot
        VStack(spacing: 6) {
            HStack {
                Text("BOX BOX").font(.race(.caption2, .black)).tracking(1).foregroundStyle(entry.livery.primary)
                Spacer()
                Text(Format.delta(s.deltaMl, entry.units))
                    .font(.race(.caption, .heavy)).monospacedDigit()
                    .foregroundStyle(Palette.delta(s.deltaMl, target: s.targetMl))
            }
            ZStack {
                TelemetryRing(progress: s.progress, pace: s.paceProgress, sectors: s.sectors, lineWidth: 9, showTicks: false, color: entry.livery.primary)
                    .widgetAccentable()
                LitresLabel(entry: entry, size: 24)
            }
            HStack(spacing: 6) {
                Text(s.pitCallLabel)
                    .font(.race(.caption2, .heavy)).monospacedDigit()
                    .foregroundStyle(s.safetyCar ? Palette.yellow : Palette.dim)
                    .lineLimit(1)
                WidgetLogButton(tyre: .soft, ml: entry.settings.tyres.soft, units: entry.units, compact: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: entry.units))
    }
}

struct MediumRaceView: View {
    let entry: RaceEntry
    var body: some View {
        let s = entry.snapshot
        HStack(spacing: 14) {
            ZStack {
                TelemetryRing(progress: s.progress, pace: s.paceProgress, sectors: s.sectors, lineWidth: 11, showTicks: false, color: entry.livery.primary)
                    .widgetAccentable()
                LitresLabel(entry: entry, size: 28)
            }
            .frame(width: 124)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: entry.units))
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TagLabel(text: s.safetyCar ? "Safety Car" : "Delta to pace", color: s.safetyCar ? Palette.yellow : Palette.dim)
                    Spacer()
                    Text(s.pitCallLabel).font(.race(.caption2, .heavy)).foregroundStyle(entry.livery.primary)
                }
                DeltaText(delta: s.deltaMl, target: s.targetMl, units: entry.units, font: .race(.title, .black))
                SectorBar(sectors: s.sectors)
                HStack(spacing: 6) {
                    WidgetLogButton(tyre: .soft, ml: entry.settings.tyres.soft, units: entry.units)
                    WidgetLogButton(tyre: .medium, ml: entry.settings.tyres.medium, units: entry.units)
                }
            }
        }
    }
}

struct LargeRaceView: View {
    let entry: RaceEntry
    var body: some View {
        let s = entry.snapshot
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("BOX BOX").font(.race(.headline, .black)).tracking(1).foregroundStyle(entry.livery.primary)
                Text(s.safetyCar ? "SAFETY CAR" : (s.chequered ? "CHEQUERED FLAG" : "SECTOR \((s.currentSector ?? 0) + 1)"))
                    .font(.race(.caption, .heavy)).foregroundStyle(s.safetyCar ? Palette.yellow : Palette.dim)
                Spacer()
                if let p = Scoring.livePosition(s) {
                    Text("P\(p)").font(.race(.headline, .black)).foregroundStyle(.white)
                }
            }
            HStack(spacing: 14) {
                ZStack {
                    TelemetryRing(progress: s.progress, pace: s.paceProgress, sectors: s.sectors, lineWidth: 11, showTicks: false, color: entry.livery.primary)
                        .widgetAccentable()
                    LitresLabel(entry: entry, size: 30)
                }
                .frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 6) {
                    TagLabel(text: "Delta to pace")
                    DeltaText(delta: s.deltaMl, target: s.targetMl, units: entry.units, font: .race(.title, .black))
                    SectorBar(sectors: s.sectors)
                    HStack {
                        TagLabel(text: "Next pit call")
                        Spacer()
                        Text(s.pitCallLabel).font(.race(.caption, .heavy)).foregroundStyle(.white)
                    }
                    HStack {
                        TagLabel(text: "Laps")
                        Spacer()
                        Text("\(s.laps.count) · last \(s.lastLap?.date.hhmm ?? "—")").font(.race(.caption, .heavy)).foregroundStyle(.white)
                    }
                }
            }
            PaceTrace(snapshot: s, units: entry.units, framed: false, height: 92)
            HStack(spacing: 6) {
                ForEach(Tyre.slicks) { t in
                    WidgetLogButton(tyre: t, ml: entry.settings.tyres[t], units: entry.units)
                }
            }
        }
    }
}

// MARK: - Lock Screen / StandBy accessories

struct CircularRaceView: View {
    let entry: RaceEntry
    var body: some View {
        let s = entry.snapshot
        Gauge(value: min(s.progress, 1)) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            Text(entry.units == .metric ? String(format: "%.1f", Double(s.intakeMl) / 1000) : Format.gauge(s.intakeMl, .imperial))
                .font(.system(.body, design: .rounded).weight(.bold))
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: entry.units))
    }
}

struct RectangularRaceView: View {
    let entry: RaceEntry
    var body: some View {
        let s = entry.snapshot
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: s.safetyCar ? "exclamationmark.triangle.fill" : "drop.fill")
                Text(entry.units == .metric ? "\(Format.gauge(s.intakeMl)) / \(Format.litres(s.targetMl)) L" : "\(Format.volume(s.intakeMl, .imperial)) / \(Format.volume(s.targetMl, .imperial))")
                    .font(.headline)
                    .monospacedDigit()
            }
            .widgetAccentable()
            Gauge(value: min(s.progress, 1)) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
            Text("\(Format.delta(s.deltaMl, entry.units)) · \(s.nextCall.map { "Box \($0.date.hhmm)" } ?? s.pitCallLabel.capitalized)")
                .font(.caption)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: entry.units))
    }
}

struct InlineRaceView: View {
    let entry: RaceEntry
    var body: some View {
        let s = entry.snapshot
        if let c = s.nextCall {
            Text("\(Image(systemName: "drop.fill")) \(Format.delta(s.deltaMl, entry.units)) · Box in \(Format.shortDuration(c.date.timeIntervalSince(s.now)))")
        } else {
            Text("\(Image(systemName: "drop.fill")) \(Format.delta(s.deltaMl, entry.units)) · \(Format.litres(s.intakeMl))/\(Format.litres(s.targetMl)) L")
        }
    }
}
