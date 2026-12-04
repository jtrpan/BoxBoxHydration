import SwiftUI
import Charts
import BoxBoxKit

/// Five quick screens: lights out, driver, race window, pit wall, disclaimer.
struct OnboardingView: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @State private var step = 0
    @State private var weight = 84.0
    @State private var height = 178.0
    @State private var wake = 7 * 60
    @State private var sleep = 22 * 60
    @State private var notificationsOn = false
    @State private var healthOn = false

    var body: some View {
        ZStack {
            RaceBackground()
            VStack(spacing: 0) {
                progress
                Group {
                    switch step {
                    case 0: LightsOutPage { next() }
                    case 1: driverPage
                    case 2: windowPage
                    case 3: pitWallPage
                    default: disclaimerPage
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
                .id(step)
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            weight = model.settings.weightKg
            height = model.settings.heightCm
            wake = model.settings.windowStartMin
            sleep = model.settings.windowEndMin
        }
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(0..<5, id: \.self) { i in
                Capsule().fill(i <= step ? livery.primary : Color.white.opacity(0.15)).frame(height: 4)
            }
        }
        .padding(.top, 12)
        .accessibilityElement()
        .accessibilityLabel("Step \(step + 1) of 5")
    }

    private func next() { withAnimation(.spring(duration: 0.5)) { step += 1 } }

    private func cta(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.race(.headline, .black))
                .tracking(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.glassProminent)
        .tint(livery.primary)
        .padding(.bottom, 24)
    }

    // MARK: Driver

    private var driverPage: some View {
        let base = TargetEngine.baseMl(weightKg: weight, mlPerKg: model.settings.mlPerKg)
        return VStack(alignment: .leading, spacing: 20) {
            Spacer()
            TagLabel(text: "Driver profile", color: livery.primary)
            Text("Weigh-in").font(.race(.largeTitle, .black)).foregroundStyle(.white)
            VStack(spacing: 12) {
                Stepper(value: $weight, in: 40...160, step: 1) {
                    LabeledContent("Weight", value: "\(Int(weight)) kg").font(.race(.title3, .bold))
                }
                Stepper(value: $height, in: 140...220, step: 1) {
                    LabeledContent("Height", value: "\(Int(height)) cm").font(.race(.title3, .bold))
                }
                Button {
                    Task {
                        healthOn = await AppServices.shared.health.requestAuthorization()
                        if let w = await AppServices.shared.health.latest(.bodyMass, unit: .gramUnit(with: .kilo)) { weight = w.rounded() }
                        if let h = await AppServices.shared.health.latest(.height, unit: .meterUnit(with: .centi)) { height = h.rounded() }
                    }
                } label: {
                    Label(healthOn ? "Imported from Apple Health" : "Import from Apple Health", systemImage: "heart.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            .padding(16)
            .background(livery.surface.opacity(0.7), in: .rect(cornerRadius: 18))
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    TagLabel(text: "Rest-day race distance")
                    Text(Format.litresUnit(base, model.units)).font(.telemetry(48)).foregroundStyle(.white)
                        .contentTransition(.numericText(value: Double(base)))
                    Text("\(Int(weight)) kg × \(Int(model.settings.mlPerKg)) ml/kg. Training adds ~\(Int(model.settings.trainingMlPerHour)) ml an hour, scaled by intensity. Swims count fully: a 2 km session adds about 450 ml.")
                        .font(.race(.footnote)).foregroundStyle(Palette.dim)
                }
            }
            .animation(.snappy, value: base)
            Spacer()
            cta("Confirm weigh-in") {
                model.updateSettings { $0.weightKg = weight; $0.heightCm = height }
                next()
            }
        }
    }

    // MARK: Window

    private var windowPage: some View {
        let today = DayClock().dayKey(for: Clock.now, in: .current)
        let curve = PaceCurve(window: DayClock().window(of: today, startMin: wake, endMin: sleep, in: .current),
                              targetMl: TargetEngine.baseMl(weightKg: weight, mlPerKg: model.settings.mlPerKg))
        return VStack(alignment: .leading, spacing: 20) {
            Spacer()
            TagLabel(text: "Race window", color: livery.primary)
            Text("When's the race?").font(.race(.largeTitle, .black)).foregroundStyle(.white)
            VStack {
                DatePicker("Lights out (wake)", selection: minuteBinding($wake), displayedComponents: .hourAndMinute)
                DatePicker("Chequered flag (wind down)", selection: minuteBinding($sleep), displayedComponents: .hourAndMinute)
            }
            .font(.race(.headline, .bold))
            .padding(16)
            .background(livery.surface.opacity(0.7), in: .rect(cornerRadius: 18))
            Panel(stripe: livery.secondary) {
                VStack(alignment: .leading, spacing: 8) {
                    TagLabel(text: "Your pace curve")
                    Chart {
                        ForEach(0...40, id: \.self) { i in
                            let x = Double(i) / 40
                            AreaMark(x: .value("t", curve.start.addingTimeInterval(curve.length * x)),
                                     y: .value("L", curve.targetMl * curve.fraction(x: x) / 1000))
                                .foregroundStyle(LinearGradient(colors: [livery.primary.opacity(0.5), livery.primary.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                        }
                    }
                    .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 3)) { v in AxisValueLabel { if let d = v.as(Date.self) { Text(d.hhmm) } } } }
                    .chartYAxis(.hidden)
                    .frame(height: 110)
                    .accessibilityHidden(true)
                    Text("Front-loaded: more in sector 1, tapering into sector 3, so you're not up at 3 am.")
                        .font(.race(.footnote)).foregroundStyle(Palette.dim)
                }
            }
            Spacer()
            cta("Lock in strategy") {
                model.updateSettings { $0.windowStartMin = wake; $0.windowEndMin = sleep }
                next()
            }
        }
    }

    private func minuteBinding(_ m: Binding<Int>) -> Binding<Date> {
        Binding(get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(m.wrappedValue * 60)) },
                set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    m.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                })
    }

    // MARK: Pit wall

    private var pitWallPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            TagLabel(text: "Pit wall", color: livery.primary)
            Text("Your race engineer").font(.race(.largeTitle, .black)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 12) {
                radio("Box, box. 400 ml down on the delta. Soft tyres, this lap.")
                radio("Sector 2 is yellow, mate. We need a stop.")
                radio("Copy. Great pit stop. 1.9 seconds. Purple sector.")
            }
            Text("Pit calls come more often when you're behind and go quiet when you're ahead. Log straight from the notification (on your phone or wrist) for a timed pit stop.")
                .font(.race(.subheadline)).foregroundStyle(Palette.dim)
            VStack(spacing: 10) {
                Button {
                    Task { notificationsOn = await Notifications.requestAuthorization() }
                } label: {
                    Label(notificationsOn ? "Pit calls enabled" : "Enable pit calls", systemImage: notificationsOn ? "checkmark.circle.fill" : "bell.badge.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                Button {
                    Task { healthOn = await AppServices.shared.health.requestAuthorization() }
                } label: {
                    Label(healthOn ? "Apple Health connected" : "Connect Apple Health (workouts, water)", systemImage: healthOn ? "checkmark.circle.fill" : "heart.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            Spacer()
            cta("Radio check complete") { next() }
        }
    }

    private func radio(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(livery.primary)
            Text("“\(text)”").font(.race(.headline, .semibold)).foregroundStyle(.white)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Disclaimer

    private var disclaimerPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Image(systemName: "cross.case.fill").font(.system(size: 44)).foregroundStyle(livery.primary)
            Text("Race control notice").font(.race(.largeTitle, .black)).foregroundStyle(.white)
            Text("Box Box is a wellness app, not medical advice. Its targets are general estimates.")
                .font(.race(.title3, .semibold)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 10) {
                Label("It never suggests more than about 1 litre an hour.", systemImage: "gauge.with.dots.needle.33percent")
                Label("If you fall behind, the Safety Car spreads catch-up into small sips and lets the rest go.", systemImage: "car.side")
                Label("Missing a day is a DNF. Shrug. Next race.", systemImage: "flag.slash")
                Label("If you have a heart or kidney condition, or take medication that affects fluids, ask your doctor first.", systemImage: "stethoscope")
                Label("Your data stays on your devices. No accounts, analytics or ads.", systemImage: "lock.fill")
            }
            .font(.race(.subheadline, .medium))
            .foregroundStyle(Palette.dim)
            Spacer()
            cta("Lights out and away we go") {
                model.updateLedger(.settings) {
                    $0.disclaimerSeen = true
                    $0.settings.onboarded = true
                    $0.settings.modified = Clock.now
                }
            }
        }
    }
}

/// Five red lights come on one by one, then all go out.
struct LightsOutPage: View {
    let done: () -> Void
    @Environment(\.livery) private var livery
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = 0
    @State private var out = false

    var body: some View {
        VStack(spacing: 36) {
            Spacer()
            HStack(spacing: 12) {
                ForEach(0..<5, id: \.self) { i in
                    VStack(spacing: 8) {
                        ForEach(0..<2, id: \.self) { _ in
                            Circle()
                                .fill(!out && i < lit ? Color.red : Color(white: 0.12))
                                .frame(width: 30, height: 30)
                                .shadow(color: !out && i < lit ? .red.opacity(0.9) : .clear, radius: 12)
                        }
                    }
                    .padding(8)
                    .background(Color.black, in: .rect(cornerRadius: 10))
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 10) {
                Text("BOX BOX")
                    .font(.system(size: 64, weight: .black).width(.compressed))
                    .foregroundStyle(.white)
                Text(out ? "LIGHTS OUT AND AWAY WE GO" : "Your race engineer for hydration")
                    .font(.race(.headline, .heavy))
                    .tracking(1)
                    .foregroundStyle(out ? livery.primary : Palette.dim)
                    .contentTransition(.opacity)
            }
            Spacer()
            Button(action: done) {
                Text("START ENGINE")
                    .font(.race(.headline, .black))
                    .tracking(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.glassProminent)
            .tint(livery.primary)
            .opacity(out ? 1 : 0.3)
            .disabled(!out)
            .padding(.bottom, 24)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: lit)
        .sensoryFeedback(.impact(weight: .heavy), trigger: out)
        .task {
            if reduceMotion { lit = 5; out = true; return }
            for i in 1...5 {
                try? await Task.sleep(for: .milliseconds(650))
                withAnimation(.easeIn(duration: 0.08)) { lit = i }
            }
            try? await Task.sleep(for: .milliseconds(Int.random(in: 700...1600)))
            withAnimation(.easeOut(duration: 0.12)) { out = true }
        }
    }
}
