import SwiftUI
import SwiftData

/// Form for creating a personal (user-defined) exercise that joins the library.
struct ExerciseEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Called with the freshly created exercise after it is saved (e.g. to auto-select it).
    var onCreate: ((Exercise) -> Void)?

    @State private var name = ""
    @State private var muscleGroup: MuscleGroup = .chest
    @State private var equipment: EquipmentType = .barbell
    @State private var movementPattern: MovementPattern = .push
    @State private var saveError: String?

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Exercise name", text: $name)
                        .font(.body)
                }

                Section {
                    Picker(selection: $muscleGroup) {
                        ForEach(MuscleGroup.allCases) { group in
                            Text(group.rawValue)
                                .lineLimit(2)
                                .tag(group)
                        }
                    } label: {
                        Text("Muscle Group")
                            .lineLimit(2)
                    }
                    Picker(selection: $equipment) {
                        ForEach(EquipmentType.allCases) { type in
                            Text(type.rawValue)
                                .lineLimit(2)
                                .tag(type)
                        }
                    } label: {
                        Text("Equipment")
                            .lineLimit(2)
                    }
                    Picker(selection: $movementPattern) {
                        ForEach(MovementPattern.allCases) { pattern in
                            Text(pattern.displayName)
                                .lineLimit(2)
                                .tag(pattern)
                        }
                    } label: {
                        Text("Movement")
                            .lineLimit(2)
                    }
                } header: {
                    Text("Details")
                } footer: {
                    Text("Cardio movements are logged by duration instead of weight and reps.")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .gymVerticalScroll()
            .navigationTitle("New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(trimmedName.isEmpty)
                        .accessibilityLabel("Save")
                }
            }
            .azarArcWatermark()
            .saveFailureAlert($saveError)
        }
    }

    private func save() {
        let exercise = Exercise(
            name: trimmedName,
            muscleGroup: muscleGroup.rawValue,
            equipment: equipment.rawValue,
            movementPattern: movementPattern.rawValue,
            isCustom: true
        )
        modelContext.insert(exercise)
        guard ModelSave.persist(modelContext) else {
            modelContext.delete(exercise)
            saveError = ModelSave.failureMessage
            return
        }
        onCreate?(exercise)
        dismiss()
    }
}
