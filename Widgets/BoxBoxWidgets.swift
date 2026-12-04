import WidgetKit
import SwiftUI
import ActivityKit
import AppIntents
import BoxBoxKit

@main
struct BoxBoxWidgetBundle: WidgetBundle {
    var body: some Widget {
        RaceWidget()
        LogControl()
        StintLiveActivity()
    }
}

// MARK: - Home / Lock Screen / StandBy

struct RaceProvider: TimelineProvider {
    func placeholder(in context: Context) -> RaceEntry { .preview }

    func getSnapshot(in context: Context, completion: @escaping (RaceEntry) -> Void) {
        completion(context.isPreview ? .preview : RaceEntry.make(PitWall.store.read(), at: .now))
    }

    /// The delta changes with time even when nothing is logged (the pace curve moves), so publish
    /// an entry every 10 minutes for 6 hours. Logs from any surface call reloadAllTimelines().
    func getTimeline(in context: Context, completion: @escaping (Timeline<RaceEntry>) -> Void) {
        let ledger = PitWall.store.read()
        let start = Date.now
        let entries = (0..<36).map { RaceEntry.make(ledger, at: start.addingTimeInterval(Double($0) * 600)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct RaceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BoxBoxRace", provider: RaceProvider()) { entry in
            RaceWidgetView(entry: entry)
        }
        .configurationDisplayName("Race")
        .description("Fuel load, delta to pace, sectors and your next pit call. Log a tyre with one tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Control Center / Action Button

struct LogControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "BoxBoxLogControl") {
            let s = PitWall.store.read().settings
            ControlWidgetButton(action: QuickLogIntent(ml: s.tyres.soft, origin: .control)) {
                Label("Log \(Format.volume(s.tyres.soft, s.units))", systemImage: "drop.fill")
            }
            .tint(Livery.named(s.livery).primary)
        }
        .displayName("Box, box")
        .description("Log a soft tyre without opening the app. Works from Control Center and the Action button.")
    }
}

// MARK: - Live Activity: the stint

struct StintLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StintAttributes.self) { context in
            StintLockView(state: context.state, livery: .named(context.attributes.liveryID))
                .activityBackgroundTint(Livery.named(context.attributes.liveryID).background.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let livery = Livery.named(context.attributes.liveryID)
            let st = context.state
            let units: Units = st.imperial ? .imperial : .metric
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        TagLabel(text: "Fuel", color: livery.primary)
                        Text("\(Format.litres(st.intakeMl))/\(Format.litres(st.targetMl)) L")
                            .font(.race(.headline, .heavy)).monospacedDigit()
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        TagLabel(text: "Delta")
                        Text(Format.delta(st.deltaMl, units))
                            .font(.race(.headline, .heavy)).monospacedDigit()
                            .foregroundStyle(Palette.delta(st.deltaMl, target: st.targetMl))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        StintCountdown(state: st, livery: livery)
                        Spacer()
                        Button(intent: QuickLogIntent(ml: st.softMl, origin: .widget)) {
                            Label("+\(Format.volume(st.softMl, units))", systemImage: "drop.fill").font(.race(.subheadline, .heavy))
                        }
                        .tint(livery.primary)
                    }
                }
            } compactLeading: {
                Image(systemName: st.safetyCar ? "exclamationmark.triangle.fill" : "drop.fill")
                    .foregroundStyle(st.safetyCar ? Palette.yellow : livery.primary)
            } compactTrailing: {
                if let next = st.nextCall, next > .now {
                    Text(timerInterval: Date.now...next, countsDown: true)
                        .font(.race(.caption, .heavy)).monospacedDigit()
                        .frame(maxWidth: 44)
                } else {
                    Text(Format.delta(st.deltaMl, units)).font(.race(.caption, .heavy))
                        .foregroundStyle(Palette.delta(st.deltaMl, target: st.targetMl))
                }
            } minimal: {
                Gauge(value: min(Double(st.intakeMl) / Double(max(st.targetMl, 1)), 1)) { EmptyView() }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(livery.primary)
            }
            .keylineTint(livery.primary)
        }
    }
}
