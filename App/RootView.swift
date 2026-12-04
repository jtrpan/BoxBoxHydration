import SwiftUI
import BoxBoxKit

enum AppTab: String, Hashable {
    case race, timing, telemetry, garage, setup
}

struct RootView: View {
    @Environment(RaceModel.self) private var model
    @State private var tab: AppTab = Demo.initialTab ?? .race

    var body: some View {
        Group {
            if Demo.showGallery {
                WidgetGallery()
            } else if model.settings.onboarded {
                TabView(selection: $tab) {
                    Tab("Race", systemImage: "gauge.with.needle.fill", value: AppTab.race) { DashboardView() }
                    Tab("Timing", systemImage: "list.number", value: AppTab.timing) { TimingView() }
                    Tab("Telemetry", systemImage: "chart.xyaxis.line", value: AppTab.telemetry) { TelemetryView() }
                    Tab("Garage", systemImage: "trophy.fill", value: AppTab.garage) { GarageView() }
                    Tab("Setup", systemImage: "slider.horizontal.3", value: AppTab.setup) { SettingsView() }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                RadioToast(toast: toast)
                    .padding(.bottom, 92)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
            }
        }
        .overlay {
            if model.celebrate {
                CelebrationOverlay().transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if let t = model.newTrophy {
                TrophyBanner(achievement: t)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(for: .seconds(4))
                        withAnimation { model.newTrophy = nil }
                    }
            }
        }
        .animation(.spring(duration: 0.45, bounce: 0.25), value: model.toast)
        .animation(.easeInOut(duration: 0.3), value: model.celebrate)
        .animation(.spring(duration: 0.45), value: model.newTrophy)
        .sensoryFeedback(.success, trigger: model.celebrate) { _, new in new }
        .task(id: model.toast?.id) {
            guard model.toast != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            withAnimation { model.toast = nil }
        }
    }
}

struct TrophyBanner: View {
    let achievement: Achievement
    @Environment(\.livery) private var livery

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: achievement.symbol)
                .font(.title2)
                .foregroundStyle(livery.primary)
                .symbolEffect(.bounce, options: .repeat(2))
            VStack(alignment: .leading) {
                TagLabel(text: "Trophy unlocked", color: livery.primary)
                Text(achievement.name).font(.race(.headline, .heavy)).foregroundStyle(.white)
            }
            Spacer()
        }
        .padding(14)
        .glassEffect(.regular.tint(livery.surface.opacity(0.4)), in: .rect(cornerRadius: 20))
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine)
    }
}
