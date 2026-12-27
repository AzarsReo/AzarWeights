import SwiftUI
import SwiftData

/// A plain-value snapshot of an `Exercise` used for safe off-main-thread filtering.
private struct ExerciseSnapshot: Identifiable {
    let id: UUID
    let name: String
    let muscleGroup: String
    let equipment: String
    let aliases: [String]
}

/// Exercise library picker (swap mid-session, template builder, etc.).
struct ExercisePickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Exercise.name) private var queriedExercises: [Exercise]
    private var allExercises: [Exercise] { queriedExercises.filter { AccountScope.shows($0.ownerUID) } }
    @State private var showingNewExercise = false
    /// Eagerly snapshotted on the main thread so filtering never touches live SwiftData models.
    @State private var snapshots: [ExerciseSnapshot] = []

    var title: String = "Choose Exercise"
    var excludingExerciseID: UUID?
    /// Pre-selects the muscle filter (e.g. when swapping for a similar movement).
    var initialMuscleFilter: MuscleGroup?
    var onSelect: (Exercise) -> Void

    @State private var searchText = ""
    @State private var muscleFilter: MuscleGroup?

    var body: some View {
        NavigationStack {
            List {
                searchSection
                muscleSection
                if filteredSnapshots.isEmpty {
                    Text(searchText.isEmpty ? "No exercises" : "No matches")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .listRowBackground(GymTheme.card)
                } else if muscleFilter == nil {
                    ForEach(groupedResults, id: \.muscle) { group in
                        Section(group.muscle) {
                            exerciseRows(group.exercises)
                        }
                    }
                } else {
                    Section {
                        exerciseRows(filteredSnapshots)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .gymVerticalScroll()
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewExercise = true
                    } label: {
                        Label("New Exercise", systemImage: "plus")
                    }
                    .accessibilityLabel("New Exercise")
                }
            }
        }
        .gymScrollingSheet()
        // The editor is a sheet, not a push. A system search bar focuses through
        // UIScreen, which iOS 26 rejects, so filtering uses the text field above.
        .sheet(isPresented: $showingNewExercise) {
            ExerciseEditorSheet()
                .gymScrollingSheet()
        }
        .onAppear {
            if muscleFilter == nil {
                muscleFilter = initialMuscleFilter
            }
            rebuildSnapshots()
        }
        .onChange(of: queriedExercises.map(\.id)) {
            rebuildSnapshots()
        }
    }

    private var searchSection: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search exercises", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
            }
            .frame(minHeight: 44)
        }
    }

    private var muscleSection: some View {
        Section {
            Picker("Muscle", selection: $muscleFilter) {
                Text("All muscles").tag(MuscleGroup?.none)
                ForEach(MuscleGroup.allCases) { group in
                    Text(group.rawValue).tag(Optional(group))
                }
            }
            .pickerStyle(.wheel)
            .gymWheelHeight(140)
            .accessibilityLabel("Muscle, \(muscleFilter?.rawValue ?? "All")")
            .listRowBackground(GymTheme.card)
        } header: {
            Text("Filter by muscle")
        }
    }

    @ViewBuilder
    private func exerciseRows(_ rows: [ExerciseSnapshot]) -> some View {
        ForEach(rows) { snapshot in
            Button {
                if let exercise = allExercises.first(where: { $0.id == snapshot.id }) {
                    onSelect(exercise)
                }
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.name)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("\(snapshot.muscleGroup) · \(snapshot.equipment)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("\(snapshot.name), \(snapshot.muscleGroup), \(snapshot.equipment)")
            .listRowBackground(GymTheme.card)
        }
    }

    // MARK: - Helpers

    /// Copies all SwiftData model values into plain structs on the main thread,
    /// so the filter computation never touches live model objects.
    private func rebuildSnapshots() {
        snapshots = allExercises.map { exercise in
            ExerciseSnapshot(
                id: exercise.id,
                name: exercise.name,
                muscleGroup: exercise.muscleGroup,
                equipment: exercise.equipment,
                aliases: exercise.aliases
            )
        }
    }

    private var filteredSnapshots: [ExerciseSnapshot] {
        snapshots.filter { snapshot in
            if let excludingExerciseID, snapshot.id == excludingExerciseID {
                return false
            }
            if let muscleFilter, snapshot.muscleGroup != muscleFilter.rawValue {
                return false
            }
            if searchText.isEmpty { return true }
            let q = searchText.lowercased()
            if snapshot.name.lowercased().contains(q) { return true }
            return snapshot.aliases.contains { $0.lowercased().contains(q) }
        }
    }

    private var groupedResults: [(muscle: String, exercises: [ExerciseSnapshot])] {
        let groups = Dictionary(grouping: filteredSnapshots, by: \.muscleGroup)
        return MuscleGroup.allCases.compactMap { group in
            guard let exercises = groups[group.rawValue], !exercises.isEmpty else { return nil }
            return (group.rawValue, exercises)
        }
    }
}
