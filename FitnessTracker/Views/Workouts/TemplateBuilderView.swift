import SwiftUI
import SwiftData

/// Build or edit a custom `WorkoutTemplate`.
struct TemplateBuilderView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var sourceTemplate: WorkoutTemplate?

    @Query(sort: \Exercise.name) private var allExercises: [Exercise]

    @State private var name: String = ""
    @State private var draftExercises: [DraftExercise] = []
    @State private var showExercisePicker = false
    @State private var editingExistingID: UUID?
    @State private var saveError: String?

    private var isEditingCustom: Bool {
        sourceTemplate?.isCustom == true
    }

    var body: some View {
        List {
            Section {
                TextField("Workout name", text: $name)
                    .font(.headline)
            }
            .listRowBackground(GymTheme.card)

            Section("Exercises") {
                ForEach($draftExercises) { $draft in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(draft.exerciseName)
                            .font(.headline)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(draft.muscleGroup)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        if draft.isCardio {
                            Text("Duration is entered during the workout.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            setRepControls($draft)
                        }
                    }
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .listRowBackground(GymTheme.card)
                }
                .onMove { indices, destination in
                    draftExercises.move(fromOffsets: indices, toOffset: destination)
                }
                .onDelete { indices in
                    draftExercises.remove(atOffsets: indices)
                }

                Button {
                    showExercisePicker = true
                } label: {
                    Label("Add Exercise", systemImage: "plus.circle.fill")
                        .foregroundStyle(GymTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Add Exercise")
                .listRowBackground(GymTheme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .gymVerticalScroll()
        .saveFailureAlert($saveError)
        .background(GymTheme.background.ignoresSafeArea())
        .navigationTitle(isEditingCustom ? "Edit Workout" : "New Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .confirmationAction) {
                if !draftExercises.isEmpty {
                    EditButton()
                }
                Button("Save") { save() }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draftExercises.isEmpty)
                    .fontWeight(.semibold)
                    .accessibilityLabel("Save")
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            ExercisePickerSheet(title: "Add Exercise") { exercise in
                draftExercises.append(
                    DraftExercise(
                        exerciseID: exercise.id,
                        exerciseName: exercise.name,
                        muscleGroup: exercise.muscleGroup,
                        isCardio: exercise.isCardio,
                        targetSets: exercise.isCardio ? 1 : 3,
                        targetRepsMin: exercise.isCardio ? 0 : 8,
                        targetRepsMax: exercise.isCardio ? 0 : 12
                    )
                )
            }
        }
        .onAppear {
            bootstrapFromSource()
        }
    }

    @ViewBuilder
    private func setRepControls(_ draft: Binding<DraftExercise>) -> some View {
        if horizontalSizeClass == .regular {
            HStack(alignment: .top, spacing: 16) {
                stepperField("Sets", value: draft.targetSets, range: 1...10)
                stepperField("Min reps", value: draft.targetRepsMin, range: 1...30)
                stepperField("Max reps", value: draft.targetRepsMax, range: 1...30)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                stepperField("Sets", value: draft.targetSets, range: 1...10)
                stepperField("Min reps", value: draft.targetRepsMin, range: 1...30)
                stepperField("Max reps", value: draft.targetRepsMax, range: 1...30)
            }
        }
    }

    private func stepperLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .multilineTextAlignment(.leading)
    }

    private func stepperControls(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        HStack(spacing: 0) {
            Button {
                value.wrappedValue = max(range.lowerBound, value.wrappedValue - 1)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.body)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Decrease \(title)")
            .accessibilityValue("\(value.wrappedValue)")

            Text("\(value.wrappedValue)")
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(minWidth: 24)
                .accessibilityHidden(true)

            Button {
                value.wrappedValue = min(range.upperBound, value.wrappedValue + 1)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.body)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Increase \(title)")
            .accessibilityValue("\(value.wrappedValue)")
        }
    }

    @ViewBuilder
    private func stepperField(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        if horizontalSizeClass == .regular {
            VStack(alignment: .leading, spacing: 4) {
                stepperLabel(title)
                stepperControls(title, value: value, range: range)
            }
        } else {
            HStack(alignment: .center, spacing: 8) {
                stepperLabel(title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                stepperControls(title, value: value, range: range)
            }
            .frame(minHeight: 44)
        }
    }

    private func bootstrapFromSource() {
        guard draftExercises.isEmpty else { return }
        guard let source = sourceTemplate else {
            name = ""
            return
        }
        editingExistingID = source.isCustom ? source.id : nil
        name = source.isCustom ? source.name : "My \(source.name)"
        draftExercises = source.orderedExercises.compactMap { te in
            guard let exercise = te.exercise else { return nil }
            return DraftExercise(
                exerciseID: exercise.id,
                exerciseName: exercise.name,
                muscleGroup: exercise.muscleGroup,
                isCardio: exercise.isCardio,
                targetSets: te.targetSets,
                targetRepsMin: te.targetRepsMin,
                targetRepsMax: te.targetRepsMax
            )
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let template: WorkoutTemplate
        if let editingID = editingExistingID,
           let existing = sourceTemplate,
           existing.id == editingID,
           existing.isCustom {
            template = existing
            template.name = trimmed
            for old in Array(template.exercises) {
                modelContext.delete(old)
            }
        } else {
            template = WorkoutTemplate(
                name: trimmed,
                isCustom: true,
                isPreset: false,
                isStarterTemplate: false,
                split: nil
            )
            modelContext.insert(template)
        }

        for (index, draft) in draftExercises.enumerated() {
            let exercise = allExercises.first { $0.id == draft.exerciseID }
            let sets = draft.isCardio ? 1 : draft.targetSets
            let minReps = draft.isCardio ? 0 : min(draft.targetRepsMin, draft.targetRepsMax)
            let maxReps = draft.isCardio ? 0 : max(draft.targetRepsMin, draft.targetRepsMax)
            let te = TemplateExercise(
                order: index,
                targetSets: sets,
                targetRepsMin: minReps,
                targetRepsMax: maxReps,
                template: template,
                exercise: exercise
            )
            modelContext.insert(te)
        }

        guard ModelSave.persist(modelContext) else {
            modelContext.rollback()
            saveError = ModelSave.failureMessage
            return
        }
        dismiss()
    }
}

struct DraftExercise: Identifiable, Hashable {
    let id = UUID()
    var exerciseID: UUID
    var exerciseName: String
    var muscleGroup: String
    var isCardio: Bool
    var targetSets: Int
    var targetRepsMin: Int
    var targetRepsMax: Int
}

#Preview {
    NavigationStack {
        TemplateBuilderView()
    }
    .preferredColorScheme(.dark)
}
