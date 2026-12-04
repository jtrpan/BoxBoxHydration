import SwiftUI
import BoxBoxKit

/// Trophy cabinet + unlockables. Unlocks are milestones on career points: nothing to buy,
/// nothing to lose, nothing expires.
struct GarageView: View {
    @Environment(RaceModel.self) private var model
    @Environment(\.livery) private var livery
    @State private var iconError: String?

    var body: some View {
        let points = model.careerPoints
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header(points)
                    trophies
                    section("Liveries") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(Livery.all) { l in
                                    let item = Garage.all.first { $0.kind == .livery && $0.id == l.id }!
                                    LiveryCard(livery: l, selected: model.settings.livery == l.id,
                                               unlocked: item.unlocked(careerPoints: points), cost: item.points) {
                                        model.updateSettings { $0.livery = l.id }
                                    }
                                }
                            }
                        }
                    }
                    section("Helmets") {
                        HStack(spacing: 12) {
                            ForEach(Garage.items(.helmet)) { h in
                                let unlocked = h.unlocked(careerPoints: points)
                                Button { model.updateSettings { $0.helmet = h.id } } label: {
                                    VStack(spacing: 6) {
                                        Helmet(design: h.id, livery: livery, size: 58)
                                            .saturation(unlocked ? 1 : 0)
                                            .opacity(unlocked ? 1 : 0.4)
                                        Text(h.name).font(.race(.caption2, .bold)).lineLimit(1)
                                        lockLabel(unlocked, h.points)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(livery.surface.opacity(0.7), in: .rect(cornerRadius: 14))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 14)
                                            .strokeBorder(model.settings.helmet == h.id ? livery.primary : Palette.hairline, lineWidth: model.settings.helmet == h.id ? 2 : 1)
                                    }
                                }
                                .buttonStyle(.plain)
                                .disabled(!unlocked)
                                .accessibilityLabel("\(h.name) helmet\(unlocked ? "" : ", locked until \(h.points) points")")
                                .accessibilityAddTraits(model.settings.helmet == h.id ? .isSelected : [])
                            }
                        }
                    }
                    section("Engineer voice") {
                        VStack(spacing: 8) {
                            ForEach(VoicePack.all) { p in
                                let item = Garage.all.first { $0.kind == .voice && $0.id == p.id }!
                                let unlocked = item.unlocked(careerPoints: points)
                                Button { model.updateSettings { $0.voice = p.id } } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: model.settings.voice == p.id ? "dot.radiowaves.left.and.right" : "radio")
                                            .foregroundStyle(model.settings.voice == p.id ? livery.primary : Palette.dim)
                                            .frame(width: 24)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(p.name).font(.race(.headline, .heavy)).foregroundStyle(.white)
                                            Text(p.blurb).font(.race(.caption)).foregroundStyle(Palette.dim)
                                            Text("“\(RaceEngineer.line(.behind, pack: p.id, seed: 3, vars: ["sector": "Sector 2", "delta": "400 ml", "tyre": "Soft", "tyreLower": "soft"]))”")
                                                .font(.race(.caption, .semibold)).foregroundStyle(.white.opacity(0.8))
                                        }
                                        Spacer()
                                        lockLabel(unlocked, item.points)
                                    }
                                    .padding(12)
                                    .background(livery.surface.opacity(0.7), in: .rect(cornerRadius: 14))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 14).strokeBorder(model.settings.voice == p.id ? livery.primary : Palette.hairline)
                                    }
                                    .opacity(unlocked ? 1 : 0.5)
                                }
                                .buttonStyle(.plain)
                                .disabled(!unlocked)
                                .accessibilityAddTraits(model.settings.voice == p.id ? .isSelected : [])
                            }
                        }
                    }
                    section("App icon") {
                        HStack(spacing: 12) {
                            ForEach(Garage.items(.icon)) { i in
                                let unlocked = i.unlocked(careerPoints: points)
                                Button { setIcon(i.id) } label: {
                                    VStack(spacing: 6) {
                                        Image("IconPreview-\(i.id == "default" ? "verde" : i.id)")
                                            .resizable()
                                            .frame(width: 62, height: 62)
                                            .clipShape(.rect(cornerRadius: 14))
                                            .saturation(unlocked ? 1 : 0)
                                            .overlay {
                                                RoundedRectangle(cornerRadius: 14)
                                                    .strokeBorder(model.settings.icon == i.id ? livery.primary : .clear, lineWidth: 3)
                                            }
                                        lockLabel(unlocked, i.points)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .disabled(!unlocked)
                                .accessibilityLabel("\(i.name) app icon\(unlocked ? "" : ", locked until \(i.points) points")")
                            }
                        }
                        if let iconError { Text(iconError).font(.race(.caption)).foregroundStyle(Palette.yellow) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 100)
            }
            .background(RaceBackground())
            .navigationTitle("Garage")
        }
    }

    private func header(_ points: Int) -> some View {
        let next = Garage.next(careerPoints: points)
        let prev = Garage.all.map(\.points).filter { $0 <= points }.max() ?? 0
        return Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading) {
                        TagLabel(text: "Career points", color: livery.primary)
                        Text("\(points)").font(.telemetry(48)).foregroundStyle(.white)
                    }
                    Spacer()
                    Helmet(design: model.settings.helmet, livery: livery, size: 70)
                }
                if let next {
                    ProgressView(value: Double(points - prev), total: Double(max(1, next.points - prev)))
                        .tint(livery.primary)
                    Text("Next unlock: \(next.name) (\(next.kind.title.lowercased())) at \(next.points) pts")
                        .font(.race(.caption, .semibold)).foregroundStyle(Palette.dim)
                } else {
                    Text("Everything unlocked. Absolute legend.").font(.race(.caption, .semibold)).foregroundStyle(Palette.dim)
                }
            }
        }
    }

    private var trophies: some View {
        let all = model.trophies
        return section("Trophy cabinet · \(all.filter { $0.earned != nil }.count)/\(all.count)") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(all) { a in TrophyCard(achievement: a) }
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TagLabel(text: title, color: .white)
            content()
        }
    }

    private func lockLabel(_ unlocked: Bool, _ cost: Int) -> some View {
        Group {
            if unlocked {
                EmptyView()
            } else {
                Label("\(cost)", systemImage: "lock.fill").font(.race(.caption2, .heavy)).foregroundStyle(Palette.dim)
            }
        }
    }

    private func setIcon(_ id: String) {
        let name: String? = id == "default" ? nil : "AppIcon-\(id.prefix(1).uppercased() + id.dropFirst())"
        UIApplication.shared.setAlternateIconName(name) { error in
            Task { @MainActor in
                if let error { iconError = error.localizedDescription } else { model.updateSettings { $0.icon = id } }
            }
        }
    }
}

struct LiveryCard: View {
    let livery: Livery
    let selected: Bool
    let unlocked: Bool
    let cost: Int
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottomLeading) {
                    CarbonFibre(base: livery.background, tile: 5)
                    LinearGradient(colors: [livery.primary, livery.primary.opacity(0.7)], startPoint: .leading, endPoint: .trailing)
                        .frame(height: 16)
                        .rotationEffect(.degrees(-12))
                        .offset(y: -22)
                    Rectangle().fill(livery.secondary).frame(height: 7).rotationEffect(.degrees(-12)).offset(y: -8)
                }
                .frame(width: 150, height: 86)
                .clipShape(.rect(cornerRadius: 12))
                HStack {
                    Text(livery.name).font(.race(.subheadline, .heavy)).foregroundStyle(.white)
                    Spacer()
                    if !unlocked { Label("\(cost)", systemImage: "lock.fill").font(.race(.caption2, .heavy)).foregroundStyle(Palette.dim) }
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(livery.primary) }
                }
            }
            .padding(8)
            .frame(width: 166)
            .background(livery.surface, in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? livery.primary : Palette.hairline, lineWidth: selected ? 2 : 1) }
            .opacity(unlocked ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
        .accessibilityLabel("\(livery.name) livery\(unlocked ? "" : ", locked until \(cost) points")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct TrophyCard: View {
    let achievement: Achievement
    @Environment(\.livery) private var livery

    var body: some View {
        let earned = achievement.earned != nil
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ZStack {
                    Circle().fill(earned ? livery.primary.opacity(0.2) : Color.white.opacity(0.06))
                    if !earned {
                        Circle().trim(from: 0, to: achievement.progress)
                            .stroke(livery.primary.opacity(0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    Image(systemName: achievement.symbol)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(earned ? livery.primary : Palette.dim)
                }
                .frame(width: 42, height: 42)
                Spacer()
                if earned {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.green)
                } else {
                    Text("\(Int(achievement.progress * 100))%").font(.race(.caption, .heavy)).foregroundStyle(Palette.dim)
                }
            }
            Text(achievement.name).font(.race(.subheadline, .heavy)).foregroundStyle(earned ? .white : .white.opacity(0.7))
            Text(achievement.detail).font(.race(.caption)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .background(livery.surface.opacity(earned ? 0.9 : 0.5), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(earned ? livery.primary.opacity(0.5) : Palette.hairline) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(achievement.name). \(achievement.detail) \(earned ? "Earned." : "\(Int(achievement.progress * 100)) percent.")")
    }
}
