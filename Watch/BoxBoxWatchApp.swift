import SwiftUI
import BoxBoxKit

@main
struct BoxBoxWatchApp: App {
    @State private var model = RaceModel()
    var body: some Scene {
        WindowGroup { Text(Format.volume(model.snapshot.intakeMl)) }
    }
}
