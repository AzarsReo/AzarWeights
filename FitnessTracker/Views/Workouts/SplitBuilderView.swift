import SwiftUI
import SwiftData

/// Build a personal workout split: a named program with an ordered list of day
/// workouts, each holding its own exercises. Saves a user `WorkoutSplit`
/// (`isPreset == false`) with child `WorkoutTemplate` days.
struct SplitBuilderView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Exercise.name) private var allExercises: [Exercise]

    @State private var name = ""
    @State private var splitDescription = ""
    @State private var days: [DraftDay] = []
    @State private var saveError: String?

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmedName.isEmpty
            && !days.isEmpty
            && days.allSatisfy { !$0.exercises.isEmpty }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Split name (e.g. Push/Pull/Legs)", text: $name)
                        .font(.headline)
                    TextField("Description (optional)", text: $splitDescription)
                        .font(.body)
                }
                .listRowBackground(GymTheme.card)

                Section("Days") {
                    ForEach($days) { $day in
                        NavigationLink {
                            SplitDayBuilderView(day: $day)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(day.name.isEmpty ? "Untitled Day" : day.name)
                                    .font(.headline)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(day.exercises.isEmpty
                                     ? "No exercises yet"
                                     : "\(day.exercises.count) exercises")
                                    .font(.caption)
                                    .foregroundStyle(day.exercises.isEmpty ? GymTheme.warning : .secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .listRowBackground(GymTheme.card)
                    }
                    .onMove { indices, destination in
                        days.move(fromOffsets: indices, toOffset: destination)
                    }
                    .onDelete { indices in
                        days.remove(atOffsets: indices)
                    }

                    Button {
                        days.append(DraftDay(name: "Day \(days.count + 1)", exercises: []))
                    } label: {
                        Label("Add Day", systemImage: "plus.circle.fill")
                            .foregroundStyle(GymTheme.accent)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Add Day")
                    .listRowBackground(GymTheme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .gymVerticalScroll()
            .saveFailureAlert($saveError)
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle("New Split")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityLabel("Cancel")
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    if !days.isEmpty {
                        EditButton()
                    }
                    Button("Save") { save() }
                        .disabled(!canSave)
                        .fontWeight(.semibold)
                        .accessibilityLabel("Save")
                }
            }
            .azarArcWatermark()
        }
    }

    private func save() {
        guard canSave else { return }

        let split = WorkoutSplit(
            name: trimmedName,
            splitDescription: splitDescription.trimmingCharacters(in: .whitespacesAndNewlines),
            daysPerWeek: days.count,
            isPreset: false
        )
        modelContext.insert(split)

        for (dayIndex, day) in days.enumerated() {
            let template = WorkoutTemplate(
                name: day.name.trimmingCharacters(in: .whitespacesAndNewlines),
                isCustom: false,
                isPreset: false,
                isStarterTemplate: false,
                dayIndex: dayIndex,
                split: split
            )
            modelContext.insert(template)

            for (order, draft) in day.exercises.enumerated() {
                let exercise = allExercises.first { $0.id == draft.exerciseID }
                let sets = draft.isCardio ? 1 : draft.targetSets
                let minReps = draft.isCardio ? 0 : min(draft.targetRepsMin, draft.targetRepsMax)
                let maxReps = draft.isCardio ? 0 : max(draft.targetRepsMin, draft.targetRepsMax)
                let te = TemplateExercise(
                    order: order,
                    targetSets: sets,
                    targetRepsMin: minReps,
                    targetRepsMax: maxReps,
                    template: template,
                    exercise: exercise
                )
                modelContext.insert(te)
            }
        }

        guard ModelSave.persist(modelContext) else {
            saveError = ModelSave.failureMessage
            return
        }
        dismiss()
    }
}

/// A single day within a draft split, before it is persisted as a `WorkoutTemplate`.
struct DraftDay: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var exercises: [DraftExercise]
}

/// Edit one day of a split: its name and its exercises (sets / rep range).
struct SplitDayBuilderView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @Binding var day: DraftDay

    @State private var showExercisePicker = false

    var body: some View {
        List {
            Section {
                TextField("Day name (e.g. Push)", text: $day.name)
                    .font(.headline)
            }
            .listRowBackground(GymTheme.card)

            Section("Exercises") {
                ForEach($day.exercises) { $draft in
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
                    day.exercises.move(fromOffsets: indices, toOffset: destination)
                }
                .onDelete { indices in
                    day.exercises.remove(atOffsets: indices)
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
        .background(GymTheme.background.ignoresSafeArea())
        .navigationTitle(day.name.isEmpty ? "Day" : day.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !day.exercises.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            ExercisePickerSheet(title: "Add Exercise") { exercise in
                day.exercises.append(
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
}
