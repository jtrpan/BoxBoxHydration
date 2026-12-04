import SwiftUI
import BoxBoxKit

@main
struct BoxBoxApp: App {
    @State private var model = RaceModel()

    var body: some Scene {
        WindowGroup {
            Text("Box Box \(Format.volume(model.snapshot.intakeMl))")
        }
    }
}
