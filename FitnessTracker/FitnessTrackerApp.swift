import SwiftUI
import SwiftData

@main
struct FitnessTrackerApp: App {
    let container: ModelContainer

    init() {
        let schema  = Schema(FitnessTrackerSchema.allTypes)
        let configuration = ModelConfiguration(
            "FitnessTracker",
            schema: schema,
            isStoredInMemoryOnly: false
        )
        do {
            container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to initialize SwiftData: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .task {
                    await MainActor.run {
                        SeedDataService.seedIfNeeded(in: container)
                    }
                }
        }
        .modelContainer(container)
    }
}

private struct RootView: View {
    @AppStorage(SettingsKeys.hasCompletedOnboarding) private var hasCompletedOnboarding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if hasCompletedOnboarding {
                MainTabView()
                    .azarArcWatermark(aboveTabBar: true)
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .azarArcWatermark()
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : GymMotion.entrance, value: hasCompletedOnboarding)
    }
}
