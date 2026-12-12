import SwiftUI
import SwiftData
import PhotosUI
import UIKit

/// Minimal settings: weight unit (default lbs), plateau toggle, and erase history.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKeys.plateauNotificationsEnabled) private var plateauNotificationsEnabled = true
    @AppStorage(SettingsKeys.victoryCharacterName) private var victoryCharacterName = ""
    @State private var confirmErase = false
    @State private var confirmSample = false
    @State private var saveError: String?
    @State private var sampleMessage: String?
    @State private var victoryPickerItem: PhotosPickerItem?
    @State private var victoryPreview: UIImage? = VictoryCharacterStore.loadImage()
    @State private var victoryImportError: String?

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
                HStack(spacing: 16) {
                    victoryThumbnail
                    VStack(alignment: .leading, spacing: 6) {
                        Text(victoryStatusTitle)
                            .font(.subheadline.weight(.semibold))
                        Text("Shown when you finish a workout, with a short congratulations line.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                TextField("Character name", text: $victoryCharacterName)
                    .textInputAutocapitalization(.words)

                PhotosPicker(selection: $victoryPickerItem, matching: .images) {
                    Label("Replace with Photo", systemImage: "photo.on.rectangle.angled")
                }
                .onChange(of: victoryPickerItem) { _, item in
                    guard let item else { return }
                    Task { await importVictoryCharacter(item) }
                }

                if VictoryCharacterStore.hasDocumentsOverride {
                    Button("Restore Bundled Image") {
                        VictoryCharacterStore.clear()
                        victoryPreview = VictoryCharacterStore.loadImage()
                    }
                }
            } header: {
                Text("Workout complete character")
            } footer: {
                Text("Bundled image lives in Resources/Images. Drop or pick another photo from this phone to override it. The app does not download characters from the web.")
            }
            .dropDestination(for: ImportedProgressPhoto.self) { items, _ in
                guard let first = items.first else { return false }
                return applyVictoryImageData(first.data)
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
        .alert("Couldn't use that image", isPresented: Binding(
            get: { victoryImportError != nil },
            set: { if !$0 { victoryImportError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(victoryImportError ?? "")
        }
    }

    private var victoryStatusTitle: String {
        if VictoryCharacterStore.hasDocumentsOverride {
            return "Custom photo"
        }
        if victoryPreview != nil {
            return "Bundled character"
        }
        return "Default: Arc"
    }

    private var victoryThumbnail: some View {
        Group {
            if let victoryPreview {
                Image(uiImage: victoryPreview)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    GymTheme.card
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundStyle(GymTheme.accent)
                }
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.brandAccent.opacity(0.35), lineWidth: 1)
        }
    }

    private func importVictoryCharacter(_ item: PhotosPickerItem) async {
        let imported = try? await item.loadTransferable(type: ImportedProgressPhoto.self)
        await MainActor.run {
            victoryPickerItem = nil
            guard let imported else {
                victoryImportError = "That file isn’t an image this phone can save."
                return
            }
            if !applyVictoryImageData(imported.data) {
                victoryImportError = "Couldn’t save that picture. Try another image."
            }
        }
    }

    @discardableResult
    private func applyVictoryImageData(_ data: Data) -> Bool {
        guard VictoryCharacterStore.save(imageData: data) else { return false }
        victoryPreview = VictoryCharacterStore.loadImage()
        return true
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
