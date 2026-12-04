import SwiftUI
import Charts
import BoxBoxKit

struct DashboardView: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showCustom = false
    @State private var showDerivation = false
    @ScaledMetric(relativeTo: .largeTitle) private var bigNumber: CGFloat = 76

    var body: some View {
        let s = model.snapshot
        ScrollView {
            VStack(spacing: 18) {
                header(s)
                statusStrip(s)
                gauge(s)
                infoRow(s)
                if let plan = s.catchUp { safetyCar(plan, s) }
                tyreButtons
                PaceTrace(snapshot: s, units: model.units)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .background(RaceBackground())
        .sheet(isPresented: $showCustom) { CustomAmountSheet() }
        .sheet(isPresented: $showDerivation) { DerivationSheet() }
        .sensoryFeedback(.impact(weight: .heavy, intensity: 0.9), trigger: model.ledger.liveDrinks.count)
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in model.tick() }
    }

    // MARK: Header

    private func header(_ s: RaceSnapshot) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                TagLabel(text: "Race day · round \(s.day.day)", color: livery.primary)
                Text(s.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                    .font(.race(.title, .black))
                    .foregroundStyle(.white)
            }
            Spacer()
            HStack(spacing: 10) {
                VStack(alignment: .trailing, spacing: 2) {
                    Label("\(model.streak.current)", systemImage: "flag.checkered")
                        .font(.race(.headline, .heavy))
                        .foregroundStyle(.white)
                    TagLabel(text: "\(model.careerPoints) pts")
                }
                Helmet(design: model.settings.helmet, livery: livery, size: 46)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Streak \(model.streak.current) chequered flags, \(model.careerPoints) career points")
        }
        .padding(.top, 8)
    }

    // MARK: Status

    private func statusStrip(_ s: RaceSnapshot) -> some View {
        let (text, color, symbol): (String, Color, String) = {
            if s.chequered { return ("Chequered flag", .white, "flag.checkered") }
            switch s.phase {
            case .formation: return ("Formation lap · lights out \(s.curve.start.hhmm)", Palette.dim, "light.beacon.max")
            case .finished: return ("Race window closed", Palette.dim, "moon.zzz.fill")
            case .racing:
                if s.safetyCar { return ("Safety Car deployed", Palette.yellow, "exclamationmark.triangle.fill") }
                let sector = (s.currentSector ?? 0) + 1
                return ("Sector \(sector) · \(s.flag.label)", Palette.flag(s.flag), "stopwatch")
            }
        }()
        return HStack(spacing: 8) {
            Label(text.uppercased(), systemImage: symbol)
                .font(.race(.footnote, .heavy))
                .tracking(1)
                .foregroundStyle(color == .white ? Color.black : color)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(color == .white ? AnyShapeStyle(.white) : AnyShapeStyle(color.opacity(0.14)), in: .capsule)
                .overlay { Capsule().strokeBorder(color.opacity(0.5)) }
            if s.wet {
                Label("WET RACE", systemImage: "cloud.heavyrain.fill")
                    .font(.race(.footnote, .heavy))
                    .foregroundStyle(Color(hex: 0x5AC8FA))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: 0x5AC8FA).opacity(0.14), in: .capsule)
            }
            Spacer()
        }
        .animation(.snappy, value: text)
    }

    // MARK: Gauge

    private func gauge(_ s: RaceSnapshot) -> some View {
        ZStack {
            TelemetryRing(progress: s.progress, pace: s.paceProgress, sectors: s.sectors, lineWidth: 24, color: livery.primary)
                .animation(reduceMotion ? .none : .spring(response: 0.8, dampingFraction: 0.72), value: s.progress)
            VStack(spacing: 2) {
                TagLabel(text: "Fuel load")
                Text(model.units == .metric ? Format.litres(s.intakeMl) : "\(Int((Double(s.intakeMl) / Format.mlPerFlOz).rounded()))")
                    .font(.telemetry(bigNumber))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(s.intakeMl)))
                    .animation(.snappy, value: s.intakeMl)
                Text("of \(model.units == .metric ? "\(Format.litres(s.targetMl)) L" : Format.volume(s.targetMl, .imperial))")
                    .font(.race(.headline, .semibold))
                    .foregroundStyle(Palette.dim)
                DeltaText(delta: s.deltaMl, target: s.targetMl, units: model.units, font: .race(.title2, .heavy))
                    .padding(.top, 6)
                    .animation(.snappy, value: s.deltaMl)
                TagLabel(text: "to pace")
            }
            .offset(y: 8)
        }
        .frame(height: 330)
        .contentShape(.rect)
        .onTapGesture { showDerivation = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Race gauge")
        .accessibilityValue(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: model.units)
                            + ". " + SectorBar.spoken(s.sectors))
        .accessibilityHint("Shows how today's race distance was calculated")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Info boxes

    private func infoRow(_ s: RaceSnapshot) -> some View {
        HStack(spacing: 10) {
            InfoBox(title: "Next pit call",
                    value: s.nextCall.map { $0.date.hhmm } ?? (s.chequered || s.phase == .finished ? "—" : "Quiet"),
                    detail: s.nextCall.map { "in \(Format.shortDuration($0.date.timeIntervalSince(s.now)))" } ?? "",
                    color: s.nextCall?.cue == .safetyCar ? Palette.yellow : livery.primary)
            InfoBox(title: "Laps",
                    value: "\(s.laps.count)",
                    detail: s.lastLap.map { "last \($0.date.hhmm)" } ?? "none yet",
                    color: livery.secondary)
            InfoBox(title: "Running",
                    value: Scoring.livePosition(s).map { "P\($0)" } ?? "—",
                    detail: s.phase == .racing ? "if it ended now" : "provisional",
                    color: Palette.purple)
        }
    }

    // MARK: Safety car

    private func safetyCar(_ plan: CatchUpPlan, _ s: RaceSnapshot) -> some View {
        Panel(stripe: Palette.yellow) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "car.side.rear.and.collision.and.car.side.front")
                    .font(.title2)
                    .foregroundStyle(Palette.yellow)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    TagLabel(text: "Safety Car · catch-up plan", color: Palette.yellow)
                    Text("\(Format.volume(plan.sipMl, model.units)) every \(plan.everyMinutes) min until \(s.curve.end.hhmm). No heroics, no chugging.")
                        .font(.race(.subheadline, .semibold))
                        .foregroundStyle(.white)
                    if plan.shortfallMl > 0 {
                        Text("Projected finish \(Format.volume(plan.projectedMl, model.units)). The last \(Format.volume(plan.shortfallMl, model.units)) can wait for tomorrow; more than ~1 L an hour isn't the move.")
                            .font(.race(.footnote))
                            .foregroundStyle(Palette.dim)
                    }
                }
            }
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: Tyres

    private var tyreButtons: some View {
        VStack(spacing: 10) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    ForEach(Tyre.slicks) { t in
                        TyreButton(tyre: t, ml: model.settings.tyres[t], units: model.units, isDefault: t == model.settings.defaultTyre) {
                            withAnimation(.snappy) { model.log(t, source: .phone) }
                        }
                    }
                }
            }
            Button { showCustom = true } label: {
                HStack {
                    TyreBadge(tyre: .inter, size: 26)
                    Text("INTERS · CUSTOM AMOUNT").font(.race(.subheadline, .heavy)).tracking(0.8)
                    Spacer()
                    Image(systemName: "dial.medium").font(.headline)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(Palette.inter.opacity(0.10)).interactive(), in: .rect(cornerRadius: 18))
            .accessibilityLabel("Log a custom amount")
        }
    }
}

struct TyreButton: View {
    let tyre: Tyre
    let ml: Int
    let units: Units
    var isDefault = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                TyreBadge(tyre: tyre, size: 50)
                Text(tyre.name.uppercased())
                    .font(.race(.headline, .black))
                    .tracking(1)
                Text(Format.volume(ml, units))
                    .font(.race(.subheadline, .semibold))
                    .foregroundStyle(Palette.dim)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(Palette.tyre(tyre).opacity(0.16)).interactive(), in: .rect(cornerRadius: 22))
        .overlay(alignment: .topTrailing) {
            if isDefault {
                Image(systemName: "hand.tap.fill").font(.caption2).foregroundStyle(Palette.dim).padding(8)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("Log \(tyre.name) tyre, \(Format.volume(ml, units))")
    }
}

struct InfoBox: View {
    let title: String
    let value: String
    let detail: String
    let color: Color
    @Environment(\.livery) private var livery

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            TagLabel(text: title, color: color)
            Text(value)
                .font(.race(.title2, .heavy))
                .monospacedDigit()
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(detail)
                .font(.race(.caption, .medium))
                .foregroundStyle(Palette.dim)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(livery.surface.opacity(0.8), in: .rect(cornerRadius: 14))
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14).fill(color).frame(height: 3)
        }
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.hairline) }
        .accessibilityElement(children: .combine)
    }
}

/// Onboard telemetry: today's intake (step line) against the pace curve, sectors shaded by colour.
struct PaceTrace: View {
    let snapshot: RaceSnapshot
    let units: Units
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

        return Panel(stripe: livery.secondary) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TagLabel(text: "Onboard telemetry · pace trace")
                    Spacer()
                    Text("ghost = pace").font(.race(.caption2, .semibold)).foregroundStyle(Palette.dim)
                }
                Chart {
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
                        AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                            .font(.race(.caption2))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing) { _ in
                        AxisGridLine().foregroundStyle(Palette.hairline)
                        AxisValueLabel().font(.race(.caption2))
                    }
                }
                .frame(height: 150)
                .accessibilityLabel("Pace trace")
                .accessibilityValue("You have \(Format.volume(s.intakeMl, units)); the pace curve is at \(Format.volume(s.expectedMl, units)).")
            }
        }
    }
}

/// How today's race distance was derived.
struct DerivationSheet: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery

    var body: some View {
        let b = model.breakdown
        let u = model.units
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        TagLabel(text: "Race distance today", color: livery.primary)
                        Text(Format.litresUnit(b.totalMl, u)).font(.telemetry(54)).foregroundStyle(.white)
                        Text(b.explanation(u)).font(.race(.subheadline, .semibold)).foregroundStyle(Palette.dim)
                    }
                    .listRowBackground(Color.clear)
                }
                Section("Breakdown") {
                    LabeledContent {
                        Text(Format.volume(b.baseMl, u)).monospacedDigit()
                    } label: {
                        Label("Base: \(Int(model.settings.weightKg)) kg × \(Int(model.settings.mlPerKg)) ml/kg", systemImage: "figure.stand")
                    }
                    ForEach(b.items, id: \.label) { item in
                        LabeledContent {
                            Text("+" + Format.volume(item.ml, u)).monospacedDigit()
                        } label: {
                            Label(item.label.capitalized, systemImage: item.symbol)
                        }
                    }
                    if let o = b.overrideMl {
                        LabeledContent("Manual override", value: Format.volume(o, u))
                    }
                }
                Section("How the pace curve works") {
                    Text("Your race distance is spread across your race window (\(Self.time(model.settings.windowStartMin))–\(Self.time(model.settings.windowEndMin))), front-loaded so mornings carry more and the last hour before bed carries less. The white marker on the gauge is where the curve says you should be right now; the delta is the gap.")
                        .font(.race(.subheadline, .regular))
                    Text("Training adds ~\(Int(model.settings.trainingMlPerHour)) ml per hour, scaled by intensity. Swims count fully: you sweat in the pool, you just don't feel it.")
                        .font(.race(.subheadline, .regular))
                }
                Section {
                    Text("Box Box is a wellness tool, not medical advice. It never asks for more than about 1 litre an hour. If you have a heart or kidney condition, ask your doctor what's right for you.")
                        .font(.race(.footnote))
                        .foregroundStyle(Palette.dim)
                }
            }
            .scrollContentBackground(.hidden)
            .background(RaceBackground())
            .navigationTitle("Race distance")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    static func time(_ minutes: Int) -> String { String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60) }
}
