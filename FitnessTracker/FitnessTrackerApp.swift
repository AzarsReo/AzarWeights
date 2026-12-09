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
            StoreProtection.remember(onDisk.url)
            StoreProtection.protectCurrentStore()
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
            RootView(storeFailed: storeFailed, container: container)
                .preferredColorScheme(.dark)
        }
        .modelContainer(container)
    }
}

private struct RootView: View {
    var storeFailed: Bool
    var container: ModelContainer
    @AppStorage(SettingsKeys.hasCompletedOnboarding) private var hasCompletedOnboarding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showStoreFailure = false
    @State private var seedFailure: String?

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
        .task {
            // Always try to load presets, including recovery (in-memory) so Active Split is not empty.
            if let message = SeedDataService.seedIfNeeded(in: container) {
                seedFailure = message
            }
            guard !storeFailed else { return }
            StoreProtection.protectCurrentStore()
            SessionViewModel().closeAbandonedSessions(in: container.mainContext)
        }
        .alert("Workouts couldn't be opened", isPresented: $showStoreFailure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The saved workouts on this phone couldn't be opened. You can look around, but nothing you do now will be kept.")
        }
        .alert("Exercise library", isPresented: Binding(
            get: { seedFailure != nil },
            set: { if !$0 { seedFailure = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(seedFailure ?? "")
        }
    }
}

/// Keeps the SwiftData store on this phone: out of backups, and unreadable while the phone is locked
/// unless the app already has the file open.
enum StoreProtection {
    private static var storeURL: URL?

    static func remember(_ url: URL) {
        storeURL = url
    }

    static func protectCurrentStore() {
        guard let storeURL else { return }
        let fileManager = FileManager.default
        let parent = storeURL.deletingLastPathComponent()
        let prefix = storeURL.lastPathComponent
        let urls: [URL]
        if let items = try? fileManager.contentsOfDirectory(
            at: parent,
            includingPropertiesForKeys: [.isDirectoryKey]
        ) {
            urls = items.filter { $0.lastPathComponent.hasPrefix(prefix) }
        } else {
            urls = [storeURL]
        }
        for url in urls {
            protect(url, fileManager: fileManager)
        }
    }

    private static func protect(_ url: URL, fileManager: FileManager) {
        var mutable = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
        // Keep the store readable after first unlock so cold launch does not fall back to a blank memory store.
        try? fileManager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        guard isDirectory,
              let children = try? fileManager.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.isDirectoryKey]
              )
        else { return }
        for child in children {
            protect(child, fileManager: fileManager)
        }
    }
}
