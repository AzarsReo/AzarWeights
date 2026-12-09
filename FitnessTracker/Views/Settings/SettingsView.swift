import SwiftUI
import SwiftData

/// Minimal settings: weight unit (default lbs), plateau toggle, and erase history.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKeys.plateauNotificationsEnabled) private var plateauNotificationsEnabled = true
    @State private var confirmErase = false
    @State private var confirmSample = false
    @State private var saveError: String?
    @State private var sampleMessage: String?

    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }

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
                Button("Generate 100 Sample Workouts") {
                    confirmSample = true
                }
                Button("Erase Workouts and Photos", role: .destructive) {
                    confirmErase = true
                }
            } header: {
                Text("On this phone")
            } footer: {
                Text("Sample workouts use your active split (for example Upper / Lower) and fill Progress with fake history. Erase removes every logged workout and progress photo; splits and custom workouts stay. Nothing is synced.")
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
        .confirmationDialog(
            "Add 100 sample workouts?",
            isPresented: $confirmSample,
            titleVisibility: .visible
        ) {
            Button("Generate") { generateSampleHistory() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Creates about 100 completed sessions from your active split so Progress charts have data. Your real logs stay; this only adds sample days.")
        }
        .alert("Sample workouts", isPresented: Binding(
            get: { sampleMessage != nil },
            set: { if !$0 { sampleMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(sampleMessage ?? "")
        }
        .saveFailureAlert($saveError)
    }

    private func generateSampleHistory() {
        let result = SampleHistoryService.generate(
            count: SampleHistoryService.defaultCount,
            in: modelContext,
            weightUnit: weightUnit
        )
        if let message = result.message {
            sampleMessage = message
        } else {
            sampleMessage = "Added \(result.created) sample workouts from your active split. Open Progress to explore the charts."
        }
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
