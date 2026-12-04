import WidgetKit
import SwiftUI
import BoxBoxKit

struct WristProvider: TimelineProvider {
    func placeholder(in context: Context) -> WristEntry { WristEntry.make(Ledger(), at: .now) }

    func getSnapshot(in context: Context, completion: @escaping (WristEntry) -> Void) {
        completion(WristEntry.make(PitWall.store.read(), at: .now))
    }

    /// Entries every 10 minutes for 6 hours: the delta drifts as the pace curve moves. Each entry
    /// carries a Smart Stack relevance score, so the widget surfaces when you fall behind or just
    /// after a workout, and sinks when you're ahead.
    func getTimeline(in context: Context, completion: @escaping (Timeline<WristEntry>) -> Void) {
        let ledger = PitWall.store.read()
        let entries = (0..<36).map { WristEntry.make(ledger, at: Date.now.addingTimeInterval(Double($0) * 600)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

@main
struct BoxBoxComplications: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BoxBoxWrist", provider: WristProvider()) { entry in
            WristComplicationView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [entry.livery.surface, entry.livery.background], startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Race")
        .description("Fuel load, delta to pace and the next pit call.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}
