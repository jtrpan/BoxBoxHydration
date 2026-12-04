import WidgetKit
import SwiftUI
import BoxBoxKit

struct Entry: TimelineEntry { let date: Date }
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) { completion(Timeline(entries: [Entry(date: .now)], policy: .atEnd)) }
}

@main
struct BoxBoxComplications: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "race", provider: Provider()) { _ in Text("BB").containerBackground(.black, for: .widget) }
            .supportedFamilies([.accessoryCircular])
    }
}
