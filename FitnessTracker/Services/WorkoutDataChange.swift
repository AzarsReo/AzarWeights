import Foundation
import SwiftData

/// Broadcast when sessions, sets, or templates change in ways that affect Progress analytics.
enum WorkoutDataChange {
    static let notification = Notification.Name("WorkoutDataDidChange")

    @MainActor
    static func notify() {
        NotificationCenter.default.post(name: notification, object: nil)
    }
}

/// One place for “did this actually land on disk?”
enum ModelSave {
    static let failureMessage = "Couldn't save on this phone. Try again."

    @MainActor
    static func persist(_ context: ModelContext) -> Bool {
        do {
            try context.save()
            AccountSyncService.schedule(context: context)
            return true
        } catch {
            return false
        }
    }
}
