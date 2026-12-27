import Foundation
import SwiftData

/// Account id stamped on local records. Empty means the row has not been claimed yet.
enum AccountScope {
    private static let lock = NSLock()
    private static var uid = ""

    static var currentUID: String {
        lock.lock()
        defer { lock.unlock() }
        return uid
    }

    static func setUID(_ value: String?) {
        lock.lock()
        uid = value ?? ""
        lock.unlock()
    }

    /// Rows visible to the current account. Tests run with an empty id, so unclaimed rows stay visible there.
    /// After sign-out the id is empty and claimed rows stay hidden.
    static func shows(_ ownerUID: String) -> Bool {
        ownerUID == currentUID
    }

    /// First sign-in on this phone claims rows that were saved before accounts existed.
    @MainActor
    static func claimUnownedRecords(uid: String, context: ModelContext) throws {
        guard !uid.isEmpty else { return }
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) where exercise.ownerUID.isEmpty {
            exercise.ownerUID = uid
        }
        for split in try context.fetch(FetchDescriptor<WorkoutSplit>()) where split.ownerUID.isEmpty {
            split.ownerUID = uid
        }
        for template in try context.fetch(FetchDescriptor<WorkoutTemplate>()) where template.ownerUID.isEmpty {
            template.ownerUID = uid
        }
        for row in try context.fetch(FetchDescriptor<TemplateExercise>()) where row.ownerUID.isEmpty {
            row.ownerUID = uid
        }
        for session in try context.fetch(FetchDescriptor<WorkoutSession>()) where session.ownerUID.isEmpty {
            session.ownerUID = uid
        }
        for row in try context.fetch(FetchDescriptor<SessionExercise>()) where row.ownerUID.isEmpty {
            row.ownerUID = uid
        }
        for set in try context.fetch(FetchDescriptor<SetLog>()) where set.ownerUID.isEmpty {
            set.ownerUID = uid
        }
        for photo in try context.fetch(FetchDescriptor<ProgressPhoto>()) where photo.ownerUID.isEmpty {
            photo.ownerUID = uid
        }
        try context.save()

        let onboardingKey = SettingsKeys.hasCompletedOnboarding + "." + uid
        if UserDefaults.standard.object(forKey: onboardingKey) == nil,
           UserDefaults.standard.bool(forKey: SettingsKeys.hasCompletedOnboarding) {
            UserDefaults.standard.set(true, forKey: onboardingKey)
        }
    }

    static func onboardingKey(for uid: String) -> String {
        SettingsKeys.hasCompletedOnboarding + "." + uid
    }
}
