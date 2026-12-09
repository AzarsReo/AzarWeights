import SwiftUI
import SwiftData

/// Minimal settings: weight unit (default lbs), plateau toggle, and erase history.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKeys.plateauNotificationsEnabled) private var plateauNotificationsEnabled = true
    @State private var confirmErase = false
    @State private var saveError: String?

    var body: some View {
        Form {
            Section {
                Picker("Weight Unit", selection: $weightUnitRaw) {
                    ForEach(WeightUnit.allCases) { unit in
                        Text(unit.displayName).tag(unit.rawValue)
                    }
                }
                .pickerStyle(.wheel)
                .gymWheelHeight()
            } header: {
                Text("Log new sets in")
            } footer: {
                Text("Pounds are the default; a new set is stored in the unit you pick, older sets keep the unit they were logged in, and charts only convert those for display.")
            }

            Section {
                Toggle("Plateau Alerts", isOn: $plateauNotificationsEnabled)
            } header: {
                Text("On the Progress tab")
            } footer: {
                Text("Shows a plateau card on Progress after a lift stays flat. This does not send a notification.")
            }

            Section {
                Button("Erase Workouts and Photos", role: .destructive) {
                    confirmErase = true
                }
            } header: {
                Text("On this phone")
            } footer: {
                Text("Deletes every logged workout and progress photo stored on this phone. They are not synced and are left out of backups. Splits and custom workouts stay.")
            }
        }
        .gymVerticalScroll()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Erase workouts and photos?",
            isPresented: $confirmErase,
            titleVisibility: .visible
        ) {
            Button("Erase", role: .destructive) { eraseHistory() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes logged sessions, sets, and progress photos from this phone.")
        }
        .saveFailureAlert($saveError)
    }

    private func eraseHistory() {
        do {
            let sessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>())
            let photos = try modelContext.fetch(FetchDescriptor<ProgressPhoto>())
            for session in sessions {
                modelContext.delete(session)
            }
            for photo in photos {
                modelContext.delete(photo)
            }
            guard ModelSave.persist(modelContext) else {
                modelContext.rollback()
                saveError = ModelSave.failureMessage
                return
            }
            StoreProtection.protectCurrentStore()
            WorkoutDataChange.notify()
        } catch {
            saveError = ModelSave.failureMessage
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
