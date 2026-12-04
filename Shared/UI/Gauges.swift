import SwiftUI
import BoxBoxKit

/// 270° telemetry trace. Outer ring: three sector segments in timing colours. Main arc: intake,
/// spring-animated. Ghost marker: where the pace curve says you should be right now.
struct TelemetryRing: View {
    var progress: Double
    var pace: Double
    var sectors: [SectorState]
    var lineWidth: CGFloat = 18
    var showTicks = true
    var color: Color

    private let sweep = 0.75
    private let start = Angle.degrees(135)

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let sectorWidth = max(3, lineWidth * 0.28)
            let inset = sectorWidth + lineWidth / 2 + 4
            ZStack {
                if showTicks { ticks(side: side) }
                // Sector ring
                ForEach(0..<3, id: \.self) { i in
                    let seg = sweep / 3
                    Circle()
                        .trim(from: seg * Double(i) + 0.004, to: seg * Double(i + 1) - 0.004)
                        .stroke(Palette.flag(sectors[safe: i]?.flag), style: StrokeStyle(lineWidth: sectorWidth, lineCap: .butt))
                        .rotationEffect(start)
                        .opacity(sectors[safe: i] == .upcoming ? 0.35 : 1)
                }
                .padding(sectorWidth / 2)
                // Track
                Circle()
                    .trim(from: 0, to: sweep)
                    .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(start)
                    .padding(inset)
                // Intake
                Circle()
                    .trim(from: 0, to: sweep * min(max(progress, 0), 1))
                    .stroke(AngularGradient(colors: [color.opacity(0.55), color], center: .center,
                                            startAngle: start, endAngle: start + .degrees(360 * sweep)),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(start)
                    .padding(inset)
                    .shadow(color: color.opacity(0.45), radius: lineWidth * 0.6)
                // Ghost car on the pace curve
                ghost(side: side, inset: inset)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func ghost(side: CGFloat, inset: CGFloat) -> some View {
        let r = side / 2 - inset
        let a = start.radians + 2 * .pi * sweep * min(max(pace, 0), 1)
        return Capsule()
            .fill(.white)
            .frame(width: 3, height: lineWidth + 10)
            .shadow(color: .black.opacity(0.6), radius: 2)
            .rotationEffect(.radians(a + .pi / 2))
            .offset(x: cos(a) * r, y: sin(a) * r)
            .accessibilityHidden(true)
    }

    private func ticks(side: CGFloat) -> some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = side / 2 - lineWidth * 0.28 - 8 - lineWidth - 4
            for i in 0...30 {
                let a = start.radians + 2 * .pi * sweep * Double(i) / 30
                let major = i % 5 == 0
                let len: CGFloat = major ? 7 : 3.5
                var p = Path()
                p.move(to: CGPoint(x: c.x + cos(a) * outer, y: c.y + sin(a) * outer))
                p.addLine(to: CGPoint(x: c.x + cos(a) * (outer - len), y: c.y + sin(a) * (outer - len)))
                ctx.stroke(p, with: .color(.white.opacity(major ? 0.45 : 0.18)), lineWidth: major ? 1.5 : 1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Three-sector bar: S1 S2 S3 in timing colours.
struct SectorBar: View {
    var sectors: [SectorState]
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 3 : 6) {
            ForEach(0..<3, id: \.self) { i in
                let s = sectors[safe: i] ?? .upcoming
                VStack(spacing: 3) {
                    Capsule()
                        .fill(Palette.flag(s.flag))
                        .opacity(s == .upcoming ? 0.4 : 1)
                        .frame(height: compact ? 4 : 6)
                        .overlay {
                            if case .live = s { Capsule().stroke(.white.opacity(0.6), lineWidth: 1) }
                        }
                    if !compact {
                        Text("S\(i + 1)")
                            .font(.race(.caption2, .heavy))
                            .foregroundStyle(s == .upcoming ? Palette.dim : .white)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(sectors))
    }

    static func spoken(_ sectors: [SectorState]) -> String {
        sectors.enumerated().map { i, s in
            switch s {
            case .upcoming: "Sector \(i + 1) not started"
            case .live(let f): "Sector \(i + 1) running \(f.label)"
            case .done(let f): "Sector \(i + 1) \(f.label)"
            }
        }.joined(separator: ", ")
    }
}

/// Tyre sidewall: coloured ring with the compound letter.
struct TyreBadge: View {
    var tyre: Tyre
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            Circle().fill(Color.black)
            Circle().strokeBorder(Palette.tyre(tyre), lineWidth: size * 0.16)
            Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1).padding(size * 0.22)
            Text(tyre.letter)
                .font(.system(size: size * 0.42, weight: .heavy).width(.condensed))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// "−320 ml" with the timing colour.
struct DeltaText: View {
    var delta: Int
    var target: Int
    var units: Units
    var font: Font = .race(.title3, .heavy)

    var body: some View {
        Text(Format.delta(delta, units))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(Palette.delta(delta, target: target))
            .contentTransition(.numericText(value: Double(delta)))
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
