import SwiftUI
import BoxBoxKit

/// Today's laps as a timing tower: lap number, time, compound, amount, gap to the previous lap.
struct TimingView: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @State private var editing: Drink?

    var body: some View {
        let s = model.snapshot
        let laps = s.laps
        let fastestPit = model.seasons.last?.fastestPitStop
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        InfoBox(title: "Laps", value: "\(laps.count)", detail: Format.volume(s.intakeMl, model.units), color: livery.primary)
                        InfoBox(title: "Avg lap", value: averageGap(laps).map { Format.gap($0) } ?? "—", detail: "between stops", color: livery.secondary)
                        InfoBox(title: "Best stop", value: laps.compactMap(\.pitStop).min().map { Format.pitStop($0) } ?? "—",
                                detail: "today", color: Palette.purple)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                Section {
                    if laps.isEmpty {
                        EmptyState(symbol: "stopwatch", title: "No laps yet",
                                   message: s.phase == .formation ? "Lights out at \(s.curve.start.hhmm). First stop's on us." : "Tap a tyre on the Race tab to log your first lap.")
                            .listRowBackground(Color.clear)
                    }
                    ForEach(Array(laps.enumerated().reversed()), id: \.element.id) { i, d in
                        TimingRow(lap: i + 1, drink: d, previous: i > 0 ? laps[i - 1] : nil,
                                  isSeasonBest: d.pitStop != nil && d.pitStop == fastestPit, units: model.units)
                            .contentShape(.rect)
                            .onTapGesture { editing = d }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { withAnimation { model.delete(d.id) } } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button { editing = d } label: { Label("Edit", systemImage: "pencil") }.tint(livery.secondary)
                            }
                            .listRowBackground(livery.surface.opacity(0.55))
                            .listRowSeparatorTint(Palette.hairline)
                            .accessibilityAction(named: "Edit") { editing = d }
                            .accessibilityAction(named: "Delete") { model.delete(d.id) }
                    }
                } header: {
                    HStack {
                        Text("LAP").frame(width: 34, alignment: .leading)
                        Text("TIME").frame(width: 58, alignment: .leading)
                        Text("TYRE")
                        Spacer()
                        Text("AMOUNT")
                        Text("GAP").frame(width: 70, alignment: .trailing)
                    }
                    .font(.race(.caption2, .heavy))
                    .foregroundStyle(Palette.dim)
                    .accessibilityHidden(true)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(RaceBackground())
            .navigationTitle("Timing sheet")
            .sheet(item: $editing) { EditLapSheet(drink: $0) }
        }
    }

    private func averageGap(_ laps: [Drink]) -> TimeInterval? {
        guard laps.count > 1 else { return nil }
        return laps.last!.date.timeIntervalSince(laps.first!.date) / Double(laps.count - 1)
    }
}

struct TimingRow: View {
    let lap: Int
    let drink: Drink
    let previous: Drink?
    let isSeasonBest: Bool
    let units: Units
    @Environment(\.livery) private var livery

    var body: some View {
        HStack(spacing: 10) {
            Text("\(lap)")
                .font(.race(.headline, .black))
                .monospacedDigit()
                .foregroundStyle(livery.onPrimary)
                .frame(width: 30, height: 28)
                .background(livery.primary, in: .rect(cornerRadius: 5))
            Text(drink.date.hhmm)
                .font(.race(.headline, .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: 52, alignment: .leading)
            TyreBadge(tyre: drink.tyre, size: 24)
            if drink.source == .watch {
                Image(systemName: "applewatch").font(.caption).foregroundStyle(Palette.dim)
            }
            Spacer(minLength: 4)
            if let p = drink.pitStop {
                Text(Format.pitStop(p))
                    .font(.race(.caption, .heavy))
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background((p < PitStop.legendary || isSeasonBest ? Palette.purple : Palette.green).opacity(0.25), in: .capsule)
                    .foregroundStyle(p < PitStop.legendary || isSeasonBest ? Palette.purple : Palette.green)
            }
            Text("+" + Format.volume(drink.ml, units))
                .font(.race(.headline, .heavy))
                .monospacedDigit()
                .foregroundStyle(.white)
            Text(previous.map { "+" + Format.gap(drink.date.timeIntervalSince($0.date)) } ?? "START")
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundStyle(previous == nil ? Palette.green : Palette.dim)
                .frame(width: 70, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var t = "Lap \(lap), \(drink.date.hhmm), \(drink.tyre.name), \(Format.volume(drink.ml, units))"
        if let p = drink.pitStop { t += ", pit stop \(String(format: "%.1f", p)) seconds" }
        if let prev = previous { t += ", \(Format.shortDuration(drink.date.timeIntervalSince(prev.date))) after the previous lap" }
        return t
    }
}

struct EditLapSheet: View {
    let drink: Drink
    @Environment(RaceModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var ml: Int
    @State private var time: Date

    init(drink: Drink) {
        self.drink = drink
        _ml = State(initialValue: drink.ml)
        _time = State(initialValue: drink.date)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Amount") {
                    Stepper(value: $ml, in: Ledger.lapRange, step: 10) {
                        Text(Format.volume(ml, model.units)).font(.race(.title2, .heavy)).monospacedDigit()
                    }
                    HStack {
                        ForEach(Tyre.slicks) { t in
                            Button { ml = model.settings.tyres[t] } label: {
                                HStack(spacing: 4) {
                                    TyreBadge(tyre: t, size: 20)
                                    Text(Format.volume(model.settings.tyres[t], model.units)).font(.race(.footnote, .bold))
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                Section("Time") {
                    DatePicker("Logged at", selection: $time, in: ...Clock.now, displayedComponents: [.date, .hourAndMinute])
                }
                Section {
                    Button("Delete lap", role: .destructive) {
                        model.delete(drink.id)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Edit lap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.edit(drink.id, ml: ml, date: time)
                        dismiss()
                    }
                    .disabled(ml == drink.ml && time == drink.date)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
