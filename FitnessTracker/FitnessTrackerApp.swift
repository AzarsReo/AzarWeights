import SwiftUI
import SwiftData

@main
struct FitnessTrackerApp: App {
    let container: ModelContainer
    /// True when the on-disk store could not be opened. The app stays usable, but nothing is kept.
    let storeFailed: Bool

    init() {
        let schema = Schema(FitnessTrackerSchema.allTypes)
        let onDisk = ModelConfiguration(
            "FitnessTracker",
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )
        if let opened = try? ModelContainer(for: schema, configurations: onDisk) {
            container = opened
            storeFailed = false
            return
        }

        let memory = ModelConfiguration(
            "FitnessTracker-Recovery",
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        do {
            container = try ModelContainer(for: schema, configurations: memory)
            storeFailed = true
        } catch {
            // An in-memory store is the last place the app can run. If this fails, SwiftData itself is unavailable.
            fatalError("Failed to initialize SwiftData: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(storeFailed: storeFailed)
                .preferredColorScheme(.dark)
                .task {
                    guard !storeFailed else { return }
                    await MainActor.run {
                        SeedDataService.seedIfNeeded(in: container)
                    }
                }
        }
        .modelContainer(container)
    }
}

private struct RootView: View {
    var storeFailed: Bool
    @AppStorage(SettingsKeys.hasCompletedOnboarding) private var hasCompletedOnboarding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showStoreFailure = false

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
        .onAppear { showStoreFailure = storeFailed }
        .alert("Workouts couldn't be opened", isPresented: $showStoreFailure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The saved workouts on this phone couldn't be opened. You can look around, but nothing you do now will be kept.")
        }
    }
}
