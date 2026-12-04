import SwiftUI
import BoxBoxKit

// MARK: - Liveries

/// A selectable team colour scheme. All original. Every livery passes WCAG AA for primary text on
/// its background/surface and on-primary text, and white is ≥ 7:1 on surfaces (tools/contrast.py).
struct Livery: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let background: Color
    let surface: Color
    let primary: Color
    let secondary: Color
    let onPrimary: Color

    static let verde = Livery(id: "verde", name: "Verde Papaya", background: Color(hex: 0x05130E), surface: Color(hex: 0x0C211A),
                              primary: Color(hex: 0xFF8A1F), secondary: Color(hex: 0x2E9E72), onPrimary: Color(hex: 0x1A0D00))
    static let neon = Livery(id: "neon", name: "Midnight Neon", background: Color(hex: 0x04070A), surface: Color(hex: 0x0D151C),
                             primary: Color(hex: 0x19E3D0), secondary: Color(hex: 0xC8FF3D), onPrimary: Color(hex: 0x00201D))
    static let glacier = Livery(id: "glacier", name: "Glacier", background: Color(hex: 0x080D13), surface: Color(hex: 0x131B24),
                                primary: Color(hex: 0x8FD3FF), secondary: Color(hex: 0xE8F1F8), onPrimary: Color(hex: 0x00243A))
    static let crimson = Livery(id: "crimson", name: "Crimson Ghost", background: Color(hex: 0x0D090A), surface: Color(hex: 0x1C1416),
                                primary: Color(hex: 0xFF4D63), secondary: Color(hex: 0xC9CED4), onPrimary: Color(hex: 0x1F0005))

    static let all = [verde, neon, glacier, crimson]
    static func named(_ id: String) -> Livery { all.first { $0.id == id } ?? .verde }
}

extension EnvironmentValues {
    @Entry var livery: Livery = .verde
}

// MARK: - Timing-screen palette

enum Palette {
    static let purple = Color(hex: 0xB866FF)
    static let green = Color(hex: 0x2BE36B)
    static let yellow = Color(hex: 0xFFD60A)
    static let soft = Color(hex: 0xFF3B3B)
    static let medium = Color(hex: 0xFFD60A)
    static let hard = Color(hex: 0xF2F2F2)
    static let inter = Color(hex: 0x3DDC84)
    static let carbon = Color(hex: 0x0A0C0E)
    static let hairline = Color.white.opacity(0.10)
    static let dim = Color.white.opacity(0.55)

    static func flag(_ f: Flag?) -> Color {
        switch f {
        case .purple: purple
        case .green: green
        case .yellow: yellow
        case nil: Color.white.opacity(0.18)
        }
    }

    static func tyre(_ t: Tyre) -> Color {
        switch t {
        case .soft: soft
        case .medium: medium
        case .hard: hard
        case .inter: inter
        }
    }

    static func delta(_ ml: Int, target: Int) -> Color {
        flag(Race.flag(deltaMl: Double(ml), targetMl: Double(target)))
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

// MARK: - Time

extension Date {
    /// 24-hour "14:40", like a timing screen, regardless of the 12/24 h locale setting.
    var hhmm: String { Date.hhmmFormatter.string(from: self) }
    private static let hhmmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "HH:mm"
        return f
    }()
}

// MARK: - Typography

extension Font {
    /// Condensed timing-graphics type that still scales with Dynamic Type.
    static func race(_ style: Font.TextStyle, _ weight: Font.Weight = .bold) -> Font {
        .system(style, design: .default, weight: weight).width(.condensed)
    }

    /// Fixed-size condensed numerals for gauges (wrap in @ScaledMetric for Dynamic Type).
    static func telemetry(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.compressed).monospacedDigit()
    }
}

// MARK: - Backgrounds

/// Woven carbon-fibre texture: alternating twill tiles with a soft diagonal sheen.
struct CarbonFibre: View {
    var base: Color = Palette.carbon
    var tile: CGFloat = 7

    var body: some View {
        Canvas(rendersAsynchronously: true) { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(base))
            let rows = Int(size.height / tile) + 1, cols = Int(size.width / tile) + 1
            var lit = Path(), shade = Path()
            for r in 0..<rows {
                for c in 0..<cols {
                    let x = CGFloat(c) * tile, y = CGFloat(r) * tile
                    // Twill: each tile is split into a lit and a shaded half, orientation alternates.
                    var tri = Path()
                    if (r + c / 2) % 2 == 0 {
                        tri.move(to: CGPoint(x: x, y: y))
                        tri.addLine(to: CGPoint(x: x + tile, y: y))
                        tri.addLine(to: CGPoint(x: x, y: y + tile))
                    } else {
                        tri.move(to: CGPoint(x: x + tile, y: y))
                        tri.addLine(to: CGPoint(x: x + tile, y: y + tile))
                        tri.addLine(to: CGPoint(x: x, y: y + tile))
                    }
                    if (r + c) % 2 == 0 { lit.addPath(tri) } else { shade.addPath(tri) }
                }
            }
            ctx.fill(lit, with: .color(.white.opacity(0.035)))
            ctx.fill(shade, with: .color(.black.opacity(0.25)))
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [.white.opacity(0.06), .clear, .white.opacity(0.03), .clear]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Full-screen app background: carbon weave tinted by the livery, with a livery glow at the top.
struct RaceBackground: View {
    @Environment(\.livery) private var livery

    var body: some View {
        ZStack {
            CarbonFibre(base: livery.background)
            RadialGradient(colors: [livery.primary.opacity(0.18), .clear], center: .top, startRadius: 10, endRadius: 420)
                .ignoresSafeArea()
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }
}

// MARK: - Small pieces

/// Timing-tower style label: tiny condensed caps.
struct TagLabel: View {
    let text: String
    var color: Color = Palette.dim

    var body: some View {
        Text(text.uppercased())
            .font(.race(.caption2, .heavy))
            .tracking(1.2)
            .foregroundStyle(color)
    }
}

/// Panel with a hairline border and a livery stripe on the left edge, like a TV graphics box.
struct Panel<Content: View>: View {
    @Environment(\.livery) private var livery
    var stripe: Color?
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(livery.surface.opacity(0.82), in: .rect(cornerRadius: 14))
            .overlay(alignment: .leading) {
                UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14)
                    .fill(stripe ?? livery.primary)
                    .frame(width: 4)
            }
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.hairline) }
    }
}
