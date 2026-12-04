import ActivityKit
import Foundation
import SwiftUI
import AppIntents
import BoxBoxKit

/// Live Activity: the current "stint" between pit stops, counting down to the next pit call.
struct StintAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var intakeMl: Int
        var targetMl: Int
        var deltaMl: Int
        var nextCall: Date?
        var lastLap: Date?
        var safetyCar: Bool
        var flags: [Flag?]
        var imperial: Bool
        var softMl: Int = 250
    }

    var liveryID: String

    static func state(_ s: RaceSnapshot, imperial: Bool, softMl: Int = 250) -> ContentState {
        // Timers count against the real clock, so undo the DEBUG screenshot clock offset (0 in release).
        ContentState(intakeMl: s.intakeMl, targetMl: s.targetMl, deltaMl: s.deltaMl,
                     nextCall: s.nextCall?.date.addingTimeInterval(-Clock.offset),
                     lastLap: s.lastLap?.date.addingTimeInterval(-Clock.offset), safetyCar: s.safetyCar, flags: s.sectors.map(\.flag), imperial: imperial, softMl: softMl)
    }
}

struct StintCountdown: View {
    let state: StintAttributes.ContentState
    let livery: Livery

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TagLabel(text: state.safetyCar ? "Safety Car · next sip" : "Box, box in", color: state.safetyCar ? Palette.yellow : livery.primary)
            if let next = state.nextCall, next > .now {
                Text(timerInterval: Date.now...next, countsDown: true)
                    .font(.telemetry(34))
                    .foregroundStyle(.white)
            } else {
                Text("BOX NOW").font(.telemetry(34)).foregroundStyle(livery.primary)
            }
        }
    }
}

struct StintLockView: View {
    let state: StintAttributes.ContentState
    let livery: Livery

    var body: some View {
        let units: Units = state.imperial ? .imperial : .metric
        HStack(spacing: 14) {
            ZStack {
                TelemetryRing(progress: Double(state.intakeMl) / Double(max(state.targetMl, 1)), pace: 0,
                              sectors: state.flags.map { $0.map(SectorState.done) ?? .upcoming },
                              lineWidth: 7, showTicks: false, color: livery.primary)
                Text(String(format: "%.1f", Double(state.intakeMl) / 1000)).font(.telemetry(18)).foregroundStyle(.white)
            }
            .frame(width: 64, height: 64)
            StintCountdown(state: state, livery: livery)
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(Format.delta(state.deltaMl, units))
                    .font(.race(.title3, .heavy)).monospacedDigit()
                    .foregroundStyle(Palette.delta(state.deltaMl, target: state.targetMl))
                Button(intent: QuickLogIntent(ml: state.softMl, origin: .widget)) {
                    Label("+\(Format.volume(state.softMl, units))", systemImage: "drop.fill").font(.race(.footnote, .heavy))
                }
                .buttonStyle(.borderedProminent)
                .tint(livery.primary)
            }
        }
        .padding(16)
    }
}
