import SwiftUI
import WidgetKit
import BoxBoxKit

struct WatchRoot: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @State private var page: Int = {
        // DEBUG screenshot aid: `-page 1` opens the tyre page, `-page 2` the crown dial.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-page"), i + 1 < args.count { return Int(args[i + 1]) ?? 0 }
        return 0
    }()

    var body: some View {
        Group {
            if ProcessInfo.processInfo.arguments.contains("-gallery") {
                WristGallery()
            } else {
                TabView(selection: $page) {
                    RacePage().tag(0)
                    TyrePage().tag(1)
                    CrownDialPage().tag(2)
                }
                .tabViewStyle(.verticalPage)
            }
        }
        .overlay(alignment: .top) {
            if let t = model.toast {
                Text(t.pitStop.map { "PIT STOP \(Format.pitStop($0))" } ?? t.message)
                    .font(.race(.footnote, .heavy))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(livery.surface.opacity(0.95), in: .capsule)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(for: .seconds(3))
                        withAnimation { model.toast = nil }
                    }
            }
        }
        .animation(.snappy, value: model.toast)
        .sensoryFeedback(.success, trigger: model.ledger.liveDrinks.count)
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in model.tick() }
    }
}

/// Glanceable race state + the double-tap "Box" button.
struct RacePage: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery

    var body: some View {
        let s = model.snapshot
        let tyre = model.settings.defaultTyre
        VStack(spacing: 4) {
            ZStack {
                TelemetryRing(progress: s.progress, pace: s.paceProgress, sectors: s.sectors, lineWidth: 8, showTicks: false, color: livery.primary)
                    .animation(.spring(response: 0.7, dampingFraction: 0.75), value: s.progress)
                VStack(spacing: -2) {
                    Text(Format.gauge(s.intakeMl, model.units))
                        .font(.telemetry(22))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(value: Double(s.intakeMl)))
                    Text("of \(Format.litresUnit(s.targetMl, model.units))")
                        .font(.race(.caption2, .bold))
                        .foregroundStyle(Palette.dim)
                }
                .offset(y: 3)
            }
            .frame(height: 118)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Format.spokenProgress(intake: s.intakeMl, target: s.targetMl, delta: s.deltaMl, units: model.units))
            HStack {
                DeltaText(delta: s.deltaMl, target: s.targetMl, units: model.units, font: .race(.footnote, .heavy))
                Spacer()
                Text(s.safetyCar ? "SAFETY CAR" : (s.nextCall.map { "BOX \($0.date.hhmm)" } ?? (s.chequered ? "FLAG" : "QUIET")))
                    .font(.race(.caption2, .heavy))
                    .foregroundStyle(s.safetyCar ? Palette.yellow : Palette.dim)
            }
            .padding(.horizontal, 6)
            Button {
                model.log(tyre, source: .watch)
            } label: {
                Label("BOX · \(Format.volume(model.settings.tyres[tyre], model.units))", systemImage: "drop.fill")
                    .font(.race(.headline, .black))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(livery.primary)
            .foregroundStyle(livery.onPrimary)
            // Double Tap (Series 9+/Ultra 2+) presses this: log the default tyre without touching the screen.
            .handGestureShortcut(.primaryAction)
            .accessibilityLabel("Log \(tyre.name) tyre, \(Format.volume(model.settings.tyres[tyre], model.units))")
        }
        .padding(.horizontal, 4)
        .containerBackground(LinearGradient(colors: [livery.surface, livery.background], startPoint: .top, endPoint: .bottom), for: .tabView)
    }
}

/// Big tyre-compound buttons.
struct TyrePage: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                TagLabel(text: "Tyre choice", color: livery.primary)
                ForEach(Tyre.slicks) { t in
                    Button {
                        model.log(t, source: .watch)
                    } label: {
                        HStack(spacing: 10) {
                            TyreBadge(tyre: t, size: 30)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(t.name.uppercased()).font(.race(.headline, .black))
                                Text(Format.volume(model.settings.tyres[t], model.units)).font(.race(.caption, .semibold)).foregroundStyle(Palette.dim)
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(Palette.tyre(t))
                    .accessibilityLabel("Log \(t.name) tyre, \(Format.volume(model.settings.tyres[t], model.units))")
                }
            }
        }
        .containerBackground(LinearGradient(colors: [livery.surface, livery.background], startPoint: .top, endPoint: .bottom), for: .tabView)
    }
}

/// Dial a custom amount with the Digital Crown: 50 ml detents with crown haptics.
struct CrownDialPage: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @State private var amount = 300.0

    var body: some View {
        VStack(spacing: 6) {
            TagLabel(text: "Inters · turn the crown", color: Palette.inter)
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(135))
                Circle()
                    .trim(from: 0, to: 0.75 * amount / 1000)
                    .stroke(Palette.inter, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .animation(.snappy, value: amount)
                Text(Format.volume(Int(amount), model.units))
                    .font(.telemetry(24))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: amount))
            }
            .frame(height: 100)
            Button {
                model.log(.inter, ml: Int(amount), source: .watch)
            } label: {
                Label("BOX", systemImage: "drop.fill").font(.race(.headline, .black)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.inter)
            .foregroundStyle(.black)
        }
        .focusable()
        .digitalCrownRotation($amount, from: 50, through: 1000, by: 50, sensitivity: .medium,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Format.volume(Int(amount), model.units))
        .accessibilityAdjustableAction { dir in
            amount = dir == .increment ? min(1000, amount + 50) : max(50, amount - 50)
        }
        .containerBackground(LinearGradient(colors: [livery.surface, livery.background], startPoint: .top, endPoint: .bottom), for: .tabView)
    }
}

/// DEBUG screenshot aid (`-gallery`): every complication family with the real complication views.
struct WristGallery: View {
    @Environment(RaceModel.self) private var model

    var body: some View {
        let entry = WristEntry.make(model.ledger, at: .now)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    WristCircular(entry: entry).frame(width: 50, height: 50)
                    WristCorner(entry: entry).frame(width: 60, height: 50)
                }
                WristRectangular(entry: entry).frame(height: 60)
                WristInline(entry: entry).font(.footnote).lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .environment(\.livery, entry.livery)
    }
}
