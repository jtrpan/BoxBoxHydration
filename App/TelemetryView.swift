import SwiftUI
import Charts
import BoxBoxKit

/// History: intake vs target, sector heatmap, championship standings with ghost cars, results.
struct TelemetryView: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @State private var range = 30

    var body: some View {
        let all = model.results + [model.today]
        let recent = Array(all.suffix(range))
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Range", selection: $range) {
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                    }
                    .pickerStyle(.segmented)

                    if model.results.isEmpty {
                        EmptyState(symbol: "chart.xyaxis.line", title: "No telemetry yet",
                                   message: "Finish your first race day and the history fills in here.")
                    } else {
                        intakeChart(recent)
                        heatmap(recent)
                        streakPanel
                        standings
                        results(Array(model.results.suffix(range).reversed()))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 100)
            }
            .background(RaceBackground())
            .navigationTitle("Telemetry")
        }
    }

    // MARK: Intake vs target

    private func intakeChart(_ rs: [RaceResult]) -> some View {
        let avg = rs.isEmpty ? 0 : rs.reduce(0) { $0 + $1.intakeMl } / rs.count
        let flags = rs.filter(\.chequered).count
        return Panel(stripe: livery.primary) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    TagLabel(text: "Fuel load vs race distance")
                    Spacer()
                    Text("avg \(Format.volume(avg, model.units)) · \(flags)/\(rs.count) 🏁")
                        .font(.race(.caption, .bold)).foregroundStyle(Palette.dim)
                }
                Chart {
                    ForEach(rs) { r in
                        BarMark(x: .value("Day", date(r.day), unit: .day), y: .value("Litres", Double(r.intakeMl) / 1000))
                            .foregroundStyle(barColor(r))
                            .cornerRadius(2)
                        LineMark(x: .value("Day", date(r.day), unit: .day), y: .value("Target", Double(r.targetMl) / 1000))
                            .interpolationMethod(.stepCenter)
                            .foregroundStyle(.white.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                }
                .chartYAxis { AxisMarks(position: .trailing) { _ in AxisGridLine().foregroundStyle(Palette.hairline); AxisValueLabel() } }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
                .frame(height: 170)
                .accessibilityLabel("Daily intake against race distance")
                .accessibilityValue("Average \(Format.volume(avg, model.units)). \(flags) of \(rs.count) days completed.")
                HStack(spacing: 14) {
                    legend(livery.primary, "Chequered")
                    legend(Palette.green, "Classified")
                    legend(Color.white.opacity(0.25), "DNF")
                    legend(.white.opacity(0.7), "Target", dashed: true)
                }
            }
        }
    }

    private func barColor(_ r: RaceResult) -> Color {
        r.chequered ? livery.primary : (r.classified ? Palette.green : Color.white.opacity(0.25))
    }

    private func legend(_ c: Color, _ t: String, dashed: Bool = false) -> some View {
        HStack(spacing: 4) {
            if dashed {
                Rectangle().fill(c).frame(width: 10, height: 2)
            } else {
                RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 10, height: 10)
            }
            Text(t).font(.race(.caption2, .semibold)).foregroundStyle(Palette.dim)
        }
    }

    // MARK: Sector heatmap

    private func heatmap(_ rs: [RaceResult]) -> some View {
        Panel(stripe: Palette.purple) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TagLabel(text: "Sector heatmap")
                    Spacer()
                    Text("\(rs.reduce(0) { $0 + $1.purpleSectors }) purple").font(.race(.caption, .bold)).foregroundStyle(Palette.purple)
                }
                HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 0) {
                    ForEach(1...3, id: \.self) { i in
                        Text("S\(i)").font(.race(.caption2, .heavy)).foregroundStyle(Palette.dim).frame(maxHeight: .infinity)
                    }
                }
                .frame(height: 74)
                .accessibilityHidden(true)
                Chart {
                    ForEach(rs) { r in
                        ForEach(Array(r.sectors.enumerated()), id: \.offset) { i, f in
                            RectangleMark(x: .value("Day", date(r.day), unit: .day), y: .value("Sector", "S\(i + 1)"),
                                          width: .ratio(0.85), height: .ratio(0.8))
                                .foregroundStyle(Palette.flag(f).opacity(r.classified || r.intakeMl > 0 ? 1 : 0.3))
                                .cornerRadius(2)
                        }
                    }
                }
                .chartYScale(domain: ["S1", "S2", "S3"])
                .chartYAxis(.hidden)
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
                .frame(height: 96)
                .accessibilityLabel("Sector heatmap")
                .accessibilityValue("\(rs.reduce(0) { $0 + $1.purpleSectors }) purple sectors in this range")
                }
                Text("Morning, afternoon and evening, by how each ended: purple ahead of pace, green on it, yellow behind.")
                    .font(.race(.caption)).foregroundStyle(Palette.dim)
            }
        }
    }

    // MARK: Streak

    private var streakPanel: some View {
        let st = model.streak
        return HStack(spacing: 10) {
            InfoBox(title: "Streak", value: "\(st.current)", detail: "chequered flags", color: livery.primary)
            InfoBox(title: "Best", value: "\(st.best)", detail: "all time", color: livery.secondary)
            InfoBox(title: "Tyre allocation", value: st.freezeAvailable ? "1 left" : "Used",
                    detail: "freeze this week", color: Palette.inter)
        }
    }

    // MARK: Championship

    private var standings: some View {
        let seasons = model.seasons
        let current = seasons.last
        let ranked = seasons.sorted { $0.points > $1.points }
        let ghosts = seasons.dropLast().suffix(3)
        return Panel(stripe: livery.secondary) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TagLabel(text: "Championship · \(current?.name ?? "")")
                    Spacer()
                    if let c = current, let pos = ranked.firstIndex(where: { $0.id == c.id }) {
                        Text("P\(pos + 1) of \(seasons.count) seasons").font(.race(.caption, .heavy)).foregroundStyle(.white)
                    }
                }
                if let c = current {
                    HStack(spacing: 18) {
                        stat("\(c.points)", "pts")
                        stat("\(c.wins)", "wins")
                        stat("\(c.podiums)", "podiums")
                        stat("\(c.dnfs)", "DNF")
                        stat(c.fastestPitStop.map { Format.pitStop($0) } ?? "—", "fastest stop")
                    }
                }
                Chart {
                    ForEach(Array(ghosts), id: \.id) { s in
                        ForEach(s.cumulative, id: \.round) { p in
                            LineMark(x: .value("Round", p.round), y: .value("Points", p.points), series: .value("Season", s.id))
                                .foregroundStyle(.white.opacity(0.25))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        }
                    }
                    if let c = current {
                        ForEach(c.cumulative, id: \.round) { p in
                            LineMark(x: .value("Round", p.round), y: .value("Points", p.points), series: .value("Season", c.id))
                                .foregroundStyle(livery.primary)
                                .lineStyle(StrokeStyle(lineWidth: 3))
                        }
                    }
                }
                .chartXScale(domain: 1...31)
                .chartYAxis { AxisMarks(position: .trailing) { _ in AxisGridLine().foregroundStyle(Palette.hairline); AxisValueLabel() } }
                .frame(height: 150)
                .accessibilityLabel("Season points by round compared with previous seasons")
                Text("Dashed lines are ghost cars: your previous seasons, round by round.")
                    .font(.race(.caption)).foregroundStyle(Palette.dim)
                ForEach(Array(ranked.prefix(5).enumerated()), id: \.element.id) { i, s in
                    HStack {
                        Text("\(i + 1)")
                            .font(.race(.subheadline, .black)).monospacedDigit()
                            .frame(width: 26, height: 24)
                            .background(s.id == current?.id ? livery.primary : Color.white.opacity(0.12), in: .rect(cornerRadius: 4))
                            .foregroundStyle(s.id == current?.id ? livery.onPrimary : .white)
                        Text(s.name).font(.race(.subheadline, .bold)).foregroundStyle(.white)
                        Spacer()
                        Text("\(s.wins) W · \(s.podiums) P").font(.race(.caption, .semibold)).foregroundStyle(Palette.dim)
                        Text("\(s.points)").font(.race(.subheadline, .heavy)).monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func stat(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(.race(.title3, .heavy)).monospacedDigit().foregroundStyle(.white)
            Text(label.uppercased()).font(.race(.caption2, .heavy)).foregroundStyle(Palette.dim)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Results

    private func results(_ rs: [RaceResult]) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                TagLabel(text: "Race results")
                ForEach(rs.prefix(14)) { r in
                    HStack(spacing: 10) {
                        Text(r.position.map { "P\($0)" } ?? "DNF")
                            .font(.race(.subheadline, .black))
                            .frame(width: 44, height: 26)
                            .background(positionColor(r.position).opacity(0.22), in: .rect(cornerRadius: 5))
                            .foregroundStyle(positionColor(r.position))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(date(r.day).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                                .font(.race(.subheadline, .bold)).foregroundStyle(.white)
                            Text("\(Format.volume(r.intakeMl, model.units)) of \(Format.volume(r.targetMl, model.units))")
                                .font(.race(.caption)).foregroundStyle(Palette.dim)
                        }
                        Spacer()
                        HStack(spacing: 2) {
                            ForEach(Array(r.sectors.enumerated()), id: \.offset) { _, f in
                                RoundedRectangle(cornerRadius: 1.5).fill(Palette.flag(f)).frame(width: 6, height: 14)
                            }
                        }
                        if r.wet { Image(systemName: "cloud.heavyrain.fill").font(.caption).foregroundStyle(Color(hex: 0x5AC8FA)) }
                        if r.chequered { Image(systemName: "flag.checkered").font(.caption).foregroundStyle(.white) }
                        Text("+\(r.points)").font(.race(.subheadline, .heavy)).monospacedDigit().frame(width: 36, alignment: .trailing)
                            .foregroundStyle(r.points > 0 ? .white : Palette.dim)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(date(r.day).formatted(date: .complete, time: .omitted)): \(r.position.map { "P\($0)" } ?? "did not finish"), \(r.points) points\(r.chequered ? ", chequered flag" : "")")
                }
            }
        }
    }

    private func positionColor(_ p: Int?) -> Color {
        switch p {
        case 1: Palette.purple
        case 2, 3: livery.primary
        case .some(let n) where n <= 10: Palette.green
        case .some: .white
        case nil: Palette.dim
        }
    }

    private func date(_ d: DayKey) -> Date {
        Calendar.current.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: 12)) ?? .now
    }
}
