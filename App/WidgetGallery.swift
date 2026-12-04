import SwiftUI
import WidgetKit
import BoxBoxKit

/// DEBUG screenshot aid (`-gallery`): every widget family rendered with the real widget views at
/// their iPhone sizes, since the simulator can't add widgets from the command line.
struct WidgetGallery: View {
    @Environment(RaceModel.self) private var model

    var body: some View {
        let entry = RaceEntry.make(model.ledger, at: .now)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if Demo.galleryLarge {
                    TagLabel(text: "Home Screen · large")
                    tile(LargeRaceView(entry: entry), 364, 382)
                    TagLabel(text: "Live Activity · stint")
                    StintLockView(state: StintAttributes.state(entry.snapshot, imperial: false), livery: entry.livery)
                        .background(entry.livery.background.opacity(0.85), in: .rect(cornerRadius: 24))
                        .frame(width: 364)
                    TagLabel(text: "StandBy · small at night")
                    SmallRaceView(entry: entry).padding(16).frame(width: 170, height: 170)
                        .background(.black).clipShape(.rect(cornerRadius: 24))
                } else {
                TagLabel(text: "Home Screen · small + medium")
                HStack(spacing: 16) {
                    tile(SmallRaceView(entry: entry), 170, 170)
                    VStack(spacing: 10) {
                        accessory(CircularRaceView(entry: entry), 72, 72)
                        accessory(InlineRaceView(entry: entry).lineLimit(1), 170, 26)
                    }
                }
                tile(MediumRaceView(entry: entry), 364, 170)
                TagLabel(text: "Lock Screen · rectangular")
                accessory(RectangularRaceView(entry: entry), 172, 76)
                }
            }
            .padding(16)
            .environment(\.livery, entry.livery)
        }
        .background(LinearGradient(colors: [Color(hex: 0x24324A), Color(hex: 0x0B1020)], startPoint: .top, endPoint: .bottom))
    }

    private func tile<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat) -> some View {
        v.padding(16)
            .frame(width: w, height: h)
            .background(WidgetBackdrop(livery: model.livery))
            .clipShape(.rect(cornerRadius: 24))
    }

    private func accessory<V: View>(_ v: V, _ w: CGFloat, _ h: CGFloat) -> some View {
        v.foregroundStyle(.white).tint(.white).frame(width: w, height: h)
    }
}
