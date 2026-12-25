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
    @State private var secondaryMuscles: Set<MuscleGroup> = []
    @State private var emphasisRegion: MuscleEmphasis?
    @State private var equipment: EquipmentType = .barbell
    @State private var movementPattern: MovementPattern = .push
    @State private var saveError: String?

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var secondaryChoices: [MuscleGroup] {
        MuscleGroup.allCases.filter { $0 != muscleGroup && $0 != .cardio }
    }

    private var emphasisChoices: [MuscleEmphasis] {
        MuscleEmphasis.regions(for: muscleGroup)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Exercise name", text: $name)
                        .font(.body)
                }

                Section {
                    Picker("Muscle Group", selection: $muscleGroup) {
                        ForEach(MuscleGroup.allCases) { group in
                            Text(group.rawValue).tag(group)
                        }
                    }
                    .pickerStyle(.wheel)
                    .gymWheelHeight()

                    Picker("Equipment", selection: $equipment) {
                        ForEach(EquipmentType.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.wheel)
                    .gymWheelHeight()

                    Picker("Movement", selection: $movementPattern) {
                        ForEach(MovementPattern.allCases) { pattern in
                            Text(pattern.displayName).tag(pattern)
                        }
                    }
                    .pickerStyle(.wheel)
                    .gymWheelHeight()
                } header: {
                    Text("Details")
                } footer: {
                    Text("Scroll each wheel to pick. Cardio movements are logged by duration instead of weight and reps.")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if muscleGroup != .cardio {
                    Section {
                        ForEach(secondaryChoices) { group in
                            Toggle(group.rawValue, isOn: secondaryBinding(for: group))
                                .frame(minHeight: 44)
                        }
                    } header: {
                        Text("Secondary muscles")
                    } footer: {
                        Text("Optional. Pick every other muscle this lift meaningfully trains.")
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !emphasisChoices.isEmpty {
                        Section {
                            Picker("Emphasis", selection: $emphasisRegion) {
                                Text("None").tag(Optional<MuscleEmphasis>.none)
                                ForEach(emphasisChoices) { region in
                                    Text(region.rawValue).tag(Optional(region))
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(minHeight: 44)
                        } header: {
                            Text("Emphasized region")
                        } footer: {
                            Text("Optional. Use this when the lift biases part of the primary muscle, such as upper chest.")
                                .font(.footnote)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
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
            .onChange(of: muscleGroup) { _, newGroup in
                secondaryMuscles.remove(newGroup)
                if emphasisRegion?.muscleGroup != newGroup {
                    emphasisRegion = nil
                }
            }
        }
    }

    private func secondaryBinding(for group: MuscleGroup) -> Binding<Bool> {
        Binding(
            get: { secondaryMuscles.contains(group) },
            set: { isOn in
                if isOn {
                    secondaryMuscles.insert(group)
                } else {
                    secondaryMuscles.remove(group)
                }
            }
        )
    }

    private func save() {
        let exercise = Exercise(
            name: trimmedName,
            muscleGroup: muscleGroup.rawValue,
            equipment: equipment.rawValue,
            movementPattern: movementPattern.rawValue,
            isCustom: true,
            secondaryMuscleGroups: secondaryMuscles.map(\.rawValue).sorted(),
            emphasisRegion: emphasisRegion?.rawValue ?? ""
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

#Preview("New exercise") {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    return ExerciseEditorSheet()
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
