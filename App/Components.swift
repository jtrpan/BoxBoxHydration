import SwiftUI
import BoxBoxKit

// MARK: - Team radio toast (with Undo)

struct RadioToast: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    let toast: RaceModel.Toast

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.title3.weight(.bold))
                .foregroundStyle(livery.primary)
                .symbolEffect(.variableColor.iterative, options: .repeat(2))
            VStack(alignment: .leading, spacing: 2) {
                TagLabel(text: toast.pitStop.map { "Pit stop · \(Format.pitStop($0))" } ?? "Team radio",
                         color: (toast.pitStop ?? 9) < PitStop.legendary ? Palette.purple : livery.primary)
                Text(toast.message)
                    .font(.race(.subheadline, .semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if toast.drink != nil {
                Button("Undo") { withAnimation(.snappy) { model.undo() } }
                    .font(.race(.subheadline, .heavy))
                    .buttonStyle(.glass)
                    .accessibilityHint("Deletes the lap you just logged")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(.regular.tint(livery.surface.opacity(0.5)), in: .rect(cornerRadius: 22))
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Chequered flag celebration

struct ChequeredFlag: View {
    var waving = true

    var body: some View {
        TimelineView(.animation(paused: !waving)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let cols = 10, rows = 7
                let w = size.width / CGFloat(cols), h = size.height / CGFloat(rows)
                for r in 0..<rows {
                    for c in 0..<cols {
                        let phase = waving ? sin(Double(c) * 0.7 - t * 6) : 0
                        let dy = CGFloat(phase) * h * 0.18 * CGFloat(c) / CGFloat(cols)
                        let shade = 0.82 + 0.18 * phase
                        let rect = CGRect(x: CGFloat(c) * w, y: CGFloat(r) * h + dy, width: w + 0.5, height: h + 0.5)
                        let base: Color = (r + c) % 2 == 0 ? .white : Color(white: 0.05)
                        ctx.fill(Path(rect), with: .color(base.opacity(shade)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct CelebrationOverlay: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 24) {
                ChequeredFlag(waving: !reduceMotion)
                    .frame(width: 260, height: 180)
                    .clipShape(.rect(cornerRadius: 6))
                    .rotation3DEffect(.degrees(reduceMotion ? 0 : -14), axis: (0, 1, 0))
                    .scaleEffect(shown ? 1 : 0.6)
                VStack(spacing: 6) {
                    Text("CHEQUERED FLAG")
                        .font(.race(.largeTitle, .black))
                        .foregroundStyle(.white)
                    Text("\(Format.volume(model.snapshot.intakeMl, model.units)) · race distance complete")
                        .font(.race(.headline, .semibold))
                        .foregroundStyle(Palette.dim)
                }
                .opacity(shown ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.6, bounce: 0.4)) { shown = true }
        }
        .onTapGesture { model.celebrate = false }
        .task {
            try? await Task.sleep(for: .seconds(3.2))
            withAnimation(.easeOut(duration: 0.4)) { model.celebrate = false }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(named: "Dismiss") { model.celebrate = false }
    }
}

// MARK: - Helmet (garage cosmetic)

struct HelmetShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX + w * 0.06, y: r.minY + h * 0.86))
        p.addCurve(to: CGPoint(x: r.minX + w * 0.48, y: r.minY + h * 0.04),
                   control1: CGPoint(x: r.minX + w * 0.0, y: r.minY + h * 0.40),
                   control2: CGPoint(x: r.minX + w * 0.18, y: r.minY + h * 0.04))
        p.addCurve(to: CGPoint(x: r.minX + w * 0.98, y: r.minY + h * 0.52),
                   control1: CGPoint(x: r.minX + w * 0.80, y: r.minY + h * 0.04),
                   control2: CGPoint(x: r.minX + w * 0.98, y: r.minY + h * 0.26))
        p.addLine(to: CGPoint(x: r.minX + w * 0.94, y: r.minY + h * 0.86))
        p.addQuadCurve(to: CGPoint(x: r.minX + w * 0.06, y: r.minY + h * 0.86),
                       control: CGPoint(x: r.minX + w * 0.5, y: r.minY + h * 0.98))
        p.closeSubpath()
        return p
    }
}

struct VisorShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX + w * 0.42, y: r.minY + h * 0.34))
        p.addLine(to: CGPoint(x: r.minX + w * 0.97, y: r.minY + h * 0.36))
        p.addLine(to: CGPoint(x: r.minX + w * 0.96, y: r.minY + h * 0.58))
        p.addLine(to: CGPoint(x: r.minX + w * 0.46, y: r.minY + h * 0.56))
        p.closeSubpath()
        return p
    }
}

struct Helmet: View {
    var design: String
    var livery: Livery
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            HelmetShape().fill(livery.primary)
            decal.clipShape(HelmetShape())
            HelmetShape().fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.3)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
            VisorShape().fill(LinearGradient(colors: [Color(white: 0.05), Color(white: 0.22)], startPoint: .top, endPoint: .bottom))
            VisorShape().stroke(.white.opacity(0.4), lineWidth: max(0.5, size / 80))
        }
        .frame(width: size, height: size * 0.8)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var decal: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            switch design {
            case "chevron":
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h * 0.62)); p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.62))
                    p.addLine(to: CGPoint(x: w * 0.45, y: h * 0.78)); p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.94))
                    p.addLine(to: CGPoint(x: 0, y: h * 0.94)); p.closeSubpath()
                }.fill(livery.secondary)
            case "halo":
                Image(systemName: "star.fill")
                    .resizable().scaledToFit()
                    .frame(width: w * 0.28)
                    .foregroundStyle(livery.secondary)
                    .position(x: w * 0.25, y: h * 0.38)
            case "chequer":
                Canvas { ctx, s in
                    let q = s.width / 10
                    for r in 0..<3 { for c in 0..<10 where (r + c) % 2 == 0 {
                        ctx.fill(Path(CGRect(x: CGFloat(c) * q, y: CGFloat(r) * q, width: q, height: q)), with: .color(.black.opacity(0.85)))
                    } }
                }
            default: // stripe
                Rectangle().fill(livery.secondary).frame(height: h * 0.12).position(x: w / 2, y: h * 0.70)
            }
        }
    }
}

// MARK: - Custom amount ("Inters") sheet

struct CustomAmountSheet: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.livery) private var livery
    @State private var ml = 330.0

    var body: some View {
        VStack(spacing: 20) {
            TagLabel(text: "Intermediates · custom amount", color: Palette.inter)
            Text(Format.volume(Int(ml), model.units))
                .font(.telemetry(64))
                .foregroundStyle(.white)
                .contentTransition(.numericText(value: ml))
                .accessibilityHidden(true)
            Slider(value: $ml, in: 50...1000, step: 10) {
                Text("Amount")
            } minimumValueLabel: { Text("50").font(.race(.caption)) } maximumValueLabel: { Text("1000").font(.race(.caption)) }
                .tint(Palette.inter)
                .accessibilityValue(Format.volume(Int(ml), model.units))
            HStack {
                ForEach([150, 330, 400, 600], id: \.self) { v in
                    Button(Format.volume(v, model.units)) { withAnimation(.snappy) { ml = Double(v) } }
                        .buttonStyle(.glass)
                        .font(.race(.footnote, .bold))
                }
            }
            Button {
                model.log(.inter, ml: Int(ml), source: .phone)
                dismiss()
            } label: {
                Label("Box, box", systemImage: "drop.fill")
                    .font(.race(.title3, .heavy))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(Palette.inter)
        }
        .padding(24)
        .presentationDetents([.height(360)])
        .presentationBackground(.ultraThinMaterial)
    }
}

// MARK: - Misc

extension Date {
    var hhmm: String { formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)) }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 40, weight: .semibold)).foregroundStyle(Palette.dim)
            Text(title).font(.race(.title3, .heavy)).foregroundStyle(.white)
            Text(message).font(.race(.subheadline, .regular)).foregroundStyle(Palette.dim).multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
