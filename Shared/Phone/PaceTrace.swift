import SwiftUI
import Charts
import BoxBoxKit

/// Onboard telemetry: today's intake (step line) against the pace curve, sectors shaded by colour.
struct PaceTrace: View {
    let snapshot: RaceSnapshot
    let units: Units
    var framed = true
    var height: CGFloat = 150
    @Environment(\.livery) private var livery

    var body: some View {
        let s = snapshot
        let c = s.curve
        let pacePoints = stride(from: 0.0, through: 1.0, by: 1.0 / 48).map {
            (c.start.addingTimeInterval(c.length * $0), c.targetMl * c.fraction(x: $0) / 1000)
        }
        var running = 0
        let laps = [(c.start, 0.0)] + s.laps.filter { $0.date >= c.start }.map { d -> (Date, Double) in
            running += d.ml
            return (d.date, Double(running) / 1000)
        }
        let before = s.laps.filter { $0.date < c.start }.reduce(0) { $0 + $1.ml }
        let actual = laps.map { ($0.0, $0.1 + Double(before) / 1000) } + [(min(max(s.now, c.start), c.end), Double(s.intakeMl) / 1000)]

        let chart = Chart {
                    ForEach(Array(c.sectors.enumerated()), id: \.offset) { i, sector in
                        RectangleMark(xStart: .value("Start", sector.lowerBound), xEnd: .value("End", sector.upperBound))
                            .foregroundStyle(Palette.flag(s.sectors[safe: i]?.flag).opacity(s.sectors[safe: i] == .upcoming ? 0.03 : 0.10))
                    }
                    ForEach(pacePoints, id: \.0) { p in
                        LineMark(x: .value("Time", p.0), y: .value("Litres", p.1), series: .value("Series", "Pace"))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    }
                    ForEach(actual, id: \.0) { p in
                        LineMark(x: .value("Time", p.0), y: .value("Litres", p.1), series: .value("Series", "You"))
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(livery.primary)
                            .lineStyle(StrokeStyle(lineWidth: 3))
                    }
                    if s.phase == .racing {
                        RuleMark(x: .value("Now", s.now))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                    }
                }
                .chartXScale(domain: c.start...c.end)
                .chartYScale(domain: 0...max(c.targetMl / 1000, Double(s.intakeMl) / 1000) * 1.05)
                .chartXAxis {
                    AxisMarks(values: c.sectors.map(\.lowerBound) + [c.end]) { v in
                        AxisGridLine().foregroundStyle(Palette.hairline)
                        AxisValueLabel {
                            if let d = v.as(Date.self) { Text(d.hhmm).font(.race(.caption2)) }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing) { _ in
                        AxisGridLine().foregroundStyle(Palette.hairline)
                        AxisValueLabel().font(.race(.caption2))
                    }
                }
                .frame(height: height)
                .accessibilityLabel("Pace trace")
                .accessibilityValue("You have \(Format.volume(s.intakeMl, units)); the pace curve is at \(Format.volume(s.expectedMl, units)).")

        if !framed { return AnyView(chart) }
        return AnyView(Panel(stripe: livery.secondary) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TagLabel(text: "Onboard telemetry · pace trace")
                    Spacer()
                    Text("dashed = pace").font(.race(.caption2, .semibold)).foregroundStyle(Palette.dim)
                }
                chart
            }
        })
    }
}

