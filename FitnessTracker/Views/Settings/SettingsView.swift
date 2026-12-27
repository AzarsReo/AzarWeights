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
                ForEach(VictoryCharacterStore.bundledCharacters) { character in
                    HStack(spacing: 14) {
                        if let image = VictoryCharacterStore.loadImage(for: character) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(character.displayName)
                                .font(.subheadline.weight(.semibold))
                            Text(character.sayings.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Text("Finish picks one at random (skips the last one when more than one exists). Add JPEGs under Resources/Images and register them in VictoryCharacterStore.bundledCharacters.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 16) {
                    victoryThumbnail
                    VStack(alignment: .leading, spacing: 6) {
                        Text(victoryStatusTitle)
                            .font(.subheadline.weight(.semibold))
                        Text("Optional Photos import joins the random pool.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                TextField("Custom character name", text: $victoryCharacterName)
                    .textInputAutocapitalization(.words)

                PhotosPicker(selection: $victoryPickerItem, matching: .images) {
                    Label("Add Custom Photo", systemImage: "photo.on.rectangle.angled")
                }
                .onChange(of: victoryPickerItem) { _, item in
                    guard let item else { return }
                    Task { await importVictoryCharacter(item) }
                }

                if VictoryCharacterStore.hasDocumentsOverride {
                    Button("Remove Custom Photo", role: .destructive) {
                        VictoryCharacterStore.clear()
                        victoryPreview = VictoryCharacterStore.loadImage()
                    }
                }
            } header: {
                Text("Workout complete characters")
            } footer: {
                Text("zoro.jpeg says “Nothing Happened”. Drop more JPEGs into Resources/Images and wire their sayings in code. The app does not download characters from the web.")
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
                if let email = AccountSession.shared.email, !email.isEmpty {
                    Text(email)
                }
                Button("Sign Out", role: .destructive) {
                    AccountSession.shared.signOut()
                }
            } header: {
                Text("Account")
            } footer: {
                Text("Signing out hides this account’s workouts on this phone. They come back when you sign in again.")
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
                Text("Sample workouts use your active split (for example Upper / Lower) and fill Progress with fake history. Erase removes this account’s logged workouts and progress photos or videos; splits and custom workouts stay. Signed-in changes sync to your account.")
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
            Text("This removes logged sessions, sets, and progress photos and videos from this phone.")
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
            return "Custom photo in pool"
        }
        let count = VictoryCharacterStore.bundledCharacters.count
        return count == 1 ? "1 bundled character" : "\(count) bundled characters"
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
            let sessions = try modelContext.fetch(FetchDescriptor<WorkoutSession>()).filter { AccountScope.shows($0.ownerUID) }
            let photos = try modelContext.fetch(FetchDescriptor<ProgressPhoto>()).filter { AccountScope.shows($0.ownerUID) }
            for session in sessions {
                AccountSyncService.noteDeleted(session: session)
                modelContext.delete(session)
            }
            for photo in photos {
                AccountSyncService.noteDeleted("photos", id: photo.id)
                ProgressVideoStore.delete(fileName: photo.videoFileName)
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
