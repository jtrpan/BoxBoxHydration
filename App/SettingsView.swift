import SwiftUI
import UniformTypeIdentifiers
import BoxBoxKit

struct SettingsView: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @State private var showDerivation = false
    @State private var healthNote: String?

    var body: some View {
        let s = model.settings
        let u = model.units
        NavigationStack {
            Form {
                Section {
                    Button { showDerivation = true } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            TagLabel(text: "Race distance today", color: livery.primary)
                            Text(model.breakdown.explanation(u)).font(.race(.headline, .bold)).foregroundStyle(.white)
                        }
                    }
                }

                Section {
                    Stepper(value: bind(\.weightKg), in: 40...160, step: 1) {
                        LabeledContent("Weight", value: "\(Int(s.weightKg)) kg")
                    }
                    Stepper(value: bind(\.heightCm), in: 140...220, step: 1) {
                        LabeledContent("Height", value: "\(Int(s.heightCm)) cm")
                    }
                    Stepper(value: bind(\.mlPerKg), in: 25...45, step: 1) {
                        LabeledContent("Base rate", value: "\(Int(s.mlPerKg)) ml/kg")
                    }
                    Stepper(value: bind(\.trainingMlPerHour), in: 250...1000, step: 50) {
                        LabeledContent("Training add-on", value: "\(Int(s.trainingMlPerHour)) ml/h")
                    }
                    Toggle("Manual race distance", isOn: Binding(
                        get: { s.targetOverrideMl != nil },
                        set: { on in model.updateSettings { $0.targetOverrideMl = on ? model.breakdown.computedMl : nil } }))
                    if let o = s.targetOverrideMl {
                        Stepper(value: Binding(get: { o }, set: { v in model.updateSettings { $0.targetOverrideMl = v } }), in: 1000...6000, step: 50) {
                            LabeledContent("Override", value: Format.volume(o, u))
                        }
                    }
                } header: { Text("Driver") } footer: {
                    Text("33 ml/kg is a common baseline for drinks; high protein intake and big training blocks justify nudging it up. Swims count fully.")
                }

                Section {
                    DatePicker("Lights out", selection: minutes(\.windowStartMin), displayedComponents: .hourAndMinute)
                    DatePicker("Chequered flag", selection: minutes(\.windowEndMin), displayedComponents: .hourAndMinute)
                    Picker("Day ends at", selection: bind(\.rolloverHour)) {
                        ForEach(0...6, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
                    }
                } header: { Text("Race window") } footer: {
                    Text("Your race distance is spread over this window, front-loaded and tapering so you're not up at 3 am. Drinks before \(String(format: "%02d:00", s.rolloverHour)) count toward the previous day.")
                }

                Section {
                    Toggle("Pit calls", isOn: bind(\.remindersOn))
                    Stepper(value: bind(\.minIntervalMin), in: 20...120, step: 5) {
                        LabeledContent("When behind, every", value: "\(s.minIntervalMin) min")
                    }
                    Stepper(value: bind(\.maxIntervalMin), in: max(s.minIntervalMin, 30)...240, step: 5) {
                        LabeledContent("When on pace, every", value: "\(s.maxIntervalMin) min")
                    }
                    Toggle(isOn: bind(\.timeSensitive)) {
                        VStack(alignment: .leading) {
                            Text("Time Sensitive")
                            Text("Lets pit calls break through Focus. Off by default. Needs the Paid signing flavor (README).").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Picker("Engineer voice", selection: bind(\.voice)) {
                        ForEach(VoicePack.all) { p in
                            let unlocked = Garage.all.first { $0.kind == .voice && $0.id == p.id }?.unlocked(careerPoints: model.careerPoints) ?? true
                            Text(unlocked ? p.name : "\(p.name) 🔒").tag(p.id).selectionDisabled(!unlocked)
                        }
                    }
                    NavigationLink("Today's pit-call plan") { PitPlanView() }
                    Button("Send a test pit call") { Notifications.sendTest(model.ledger) }
                } header: { Text("Pit wall") } footer: {
                    Text("Calls get more frequent when you're behind and go quiet when you're ahead. Logging anywhere (watch, widget, Siri, the notification itself) pushes the next call out.")
                }

                Section("Tyres & display") {
                    tyreStepper(.soft, \.tyres.soft)
                    tyreStepper(.medium, \.tyres.medium)
                    tyreStepper(.hard, \.tyres.hard)
                    Picker("Default (double tap, Siri)", selection: bind(\.defaultTyre)) {
                        ForEach(Tyre.slicks) { Text($0.name).tag($0) }
                    }
                    Picker("Livery", selection: bind(\.livery)) {
                        ForEach(Livery.all) { l in
                            let unlocked = Garage.all.first { $0.kind == .livery && $0.id == l.id }?.unlocked(careerPoints: model.careerPoints) ?? true
                            Text(unlocked ? l.name : "\(l.name) 🔒").tag(l.id).selectionDisabled(!unlocked)
                        }
                    }
                    Picker("Units", selection: bind(\.imperial)) {
                        Text("Metric (ml, L)").tag(false)
                        Text("Imperial (fl oz)").tag(true)
                    }
                }

                Section {
                    Button("Connect Apple Health") {
                        Task {
                            let ok = await AppServices.shared.health.requestAuthorization()
                            healthNote = ok ? "Connected. Drinks are written as Water; workouts set wet races." : "Health isn't available. Box Box works fine without it."
                        }
                    }
                    if let healthNote { Text(healthNote).font(.footnote).foregroundStyle(.secondary) }
                } header: { Text("Apple Health") } footer: {
                    Text("Reads workouts, active energy, weight and height. Writes each lap as Water and removes it again on undo. You can change access in Settings › Health › Data Access.")
                }

                Section {
                    Toggle("Stint tracker (Live Activity)", isOn: bind(\.liveActivity))
                    Toggle("Hot-day bump", isOn: bind(\.heatEnabled))
                    if s.heatEnabled {
                        let key = model.snapshot.day.description
                        let temp = model.ledger.heat[key] ?? 20
                        Stepper(value: Binding(get: { temp }, set: { v in model.updateLedger { $0.heat[key] = v } }), in: 0...45, step: 1) {
                            LabeledContent("Today's forecast high", value: "\(Int(temp)) °C")
                        }
                    }
                } header: { Text("Extras") } footer: {
                    Text("The stint tracker counts down to your next pit call on the Lock Screen and Dynamic Island. The hot-day bump adds +250 ml from 25 °C, +500 from 30 °C, +750 from 35 °C. Enter today's high yourself; nothing leaves your phone.")
                }

                Section("Data") {
                    ShareLink(item: CSVExport(text: CSV.laps(model.ledger)), preview: SharePreview("Box Box laps.csv")) {
                        Label("Export laps (CSV)", systemImage: "square.and.arrow.up")
                    }
                    if !PitWall.store.isInAppGroup {
                        Label("App Group not provisioned: widgets can't see your data. See README.", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(Palette.yellow)
                    }
                }

                Section {
                    Text("Box Box is a wellness app, not medical advice. It never suggests more than about 1 litre an hour and spreads any catch-up out. If you have a heart or kidney condition, ask your doctor what's right for you.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    #if DEBUG
                    Button("Replay onboarding") { model.updateSettings { $0.onboarded = false } }
                    #endif
                }
            }
            .scrollContentBackground(.hidden)
            .background(RaceBackground())
            .navigationTitle("Setup")
            .sheet(isPresented: $showDerivation) { DerivationSheet() }
        }
    }

    private func bind<T>(_ kp: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { model.settings[keyPath: kp] }, set: { v in model.updateSettings { $0[keyPath: kp] = v } })
    }

    private func minutes(_ kp: WritableKeyPath<Settings, Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(model.settings[keyPath: kp] * 60)) },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                model.updateSettings { $0[keyPath: kp] = (c.hour ?? 0) * 60 + (c.minute ?? 0) }
            })
    }

    private func tyreStepper(_ t: Tyre, _ kp: WritableKeyPath<Settings, Int>) -> some View {
        Stepper(value: bind(kp), in: 50...1000, step: 25) {
            HStack {
                TyreBadge(tyre: t, size: 22)
                LabeledContent(t.name, value: Format.volume(model.settings[keyPath: kp], model.units))
            }
        }
    }
}

struct CSVExport: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.text.utf8) }
            .suggestedFileName("boxbox-laps.csv")
    }
}

/// Today's planned pit calls, so the schedule is inspectable rather than magic.
struct PitPlanView: View {
    @Environment(RaceModel.self) private var model

    var body: some View {
        let calls = model.ledger.plannedCalls.filter { $0.day == model.snapshot.day }
        List {
            if calls.isEmpty {
                EmptyState(symbol: "bell.slash", title: "Pit wall is quiet", message: "No more calls planned today. Either you're ahead, or the window has closed.")
            }
            ForEach(calls) { c in
                let m = RaceEngineer.message(for: c, pack: model.settings.voice, units: model.units,
                                             extra: ["target": Format.volume(model.snapshot.targetMl, model.units)])
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(c.date.hhmm).font(.race(.headline, .heavy)).monospacedDigit()
                        Text(m.title).font(.race(.caption, .heavy)).foregroundStyle(c.cue == .safetyCar ? Palette.yellow : Palette.dim)
                        Spacer()
                        Text(Format.delta(c.deltaMl, model.units)).font(.race(.subheadline, .bold)).monospacedDigit()
                            .foregroundStyle(Palette.delta(c.deltaMl, target: model.snapshot.targetMl))
                    }
                    Text(m.body).font(.race(.subheadline)).foregroundStyle(.secondary)
                }
                .opacity(c.date < Clock.now ? 0.4 : 1)
            }
        }
        .navigationTitle("Pit-call plan")
    }
}
