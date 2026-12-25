import SwiftUI
import SwiftData
import UIKit

/// Check-in → log sets/reps/weight (or cardio duration) → check-out.
struct ActiveSessionView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue

    @Bindable var viewModel: SessionViewModel
    @State private var expandedExerciseID: UUID?
    @State private var showDiscardConfirm = false
    @State private var swapTarget: SessionExercise?
    @State private var pendingSwapConfirm: SessionExercise?
    @State private var showAddExercise = false
    @State private var pendingRemoveExercise: SessionExercise?
    @State private var showSaveWorkoutAlert = false
    @State private var saveWorkoutName = ""
    /// Last logged sets, loaded once per exercise so the logging screen does not re-fetch history on every redraw.
    @State private var ghostSetsByExercise: [UUID: [SetLog]] = [:]

    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }

    init(session: WorkoutSession, viewModel: SessionViewModel) {
        self.viewModel = viewModel
        if viewModel.session?.id != session.id {
            viewModel.resume(session)
        }
    }

    var body: some View {
        Group {
            if viewModel.showSummary {
                summaryView
            } else if let session = viewModel.session {
                sessionContent(session)
            } else {
                ContentUnavailableView("No Session", systemImage: "exclamationmark.triangle")
            }
        }
        .background(GymTheme.background.ignoresSafeArea())
        .navigationTitle(viewModel.session?.displayName ?? "Workout")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(viewModel.showSummary)
        .toolbar {
            if !viewModel.showSummary {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard") {
                        showDiscardConfirm = true
                    }
                    .foregroundStyle(GymTheme.danger)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish") {
                        hideKeyboard()
                        viewModel.checkOut(context: modelContext, weightUnit: weightUnit)
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(GymTheme.accent)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                        .fontWeight(.semibold)
                }
            }
        }
        .confirmationDialog(
            "Discard this workout?",
            isPresented: $showDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button("Discard Workout", role: .destructive) {
                guard viewModel.deleteSession(context: modelContext) else { return }
                dismiss()
            }
            Button("Keep Working", role: .cancel) {}
        } message: {
            Text("All logged sets for this session will be permanently deleted.")
        }
        .confirmationDialog(
            "Replace this exercise?",
            isPresented: Binding(
                get: { pendingSwapConfirm != nil },
                set: { if !$0 { pendingSwapConfirm = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Replace and Clear Sets", role: .destructive) {
                if let pendingSwapConfirm {
                    swapTarget = pendingSwapConfirm
                }
                pendingSwapConfirm = nil
            }
            Button("Cancel", role: .cancel) {
                pendingSwapConfirm = nil
            }
        } message: {
            Text(
                "Logged sets for \(pendingSwapConfirm?.exercise?.name ?? "this exercise") will be removed."
            )
        }
        .saveFailureAlert(Binding(
            get: { viewModel.saveError },
            set: { viewModel.saveError = $0 }
        ))
        .onAppear {
            reloadGhosts()
            expandFirstIncompleteIfNeeded()
        }
        .onChange(of: viewModel.session?.id) { _, _ in
            reloadGhosts()
            expandedExerciseID = nil
            expandFirstIncompleteIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: WorkoutDataChange.notification)) { _ in
            if viewModel.session?.isDeleted == true {
                viewModel.releaseIfDeleted()
                dismiss()
            }
        }
        .sheet(item: $swapTarget) { target in
            ExercisePickerSheet(
                title: "Replace \(target.exercise?.name ?? "Exercise")",
                excludingExerciseID: target.exercise?.id,
                initialMuscleFilter: target.exercise?.muscleGroupEnum
            ) { newExercise in
                viewModel.swapExercise(
                    target,
                    to: newExercise,
                    context: modelContext,
                    weightUnit: weightUnit
                )
                reloadGhosts()
                expandedExerciseID = target.id
            }
        }
        .sheet(isPresented: $showAddExercise) {
            ExercisePickerSheet(title: "Add Exercise") { exercise in
                viewModel.addExercise(exercise, context: modelContext, weightUnit: weightUnit)
                reloadGhosts()
                if let added = viewModel.session?.orderedExercises.last {
                    expandedExerciseID = added.id
                }
            }
        }
        .confirmationDialog(
            "Remove this exercise?",
            isPresented: Binding(
                get: { pendingRemoveExercise != nil },
                set: { if !$0 { pendingRemoveExercise = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Exercise", role: .destructive) {
                if let pendingRemoveExercise {
                    let removedID = pendingRemoveExercise.id
                    if viewModel.removeExercise(pendingRemoveExercise, context: modelContext) {
                        if expandedExerciseID == removedID {
                            expandedExerciseID = nil
                            expandFirstIncompleteIfNeeded()
                        }
                        reloadGhosts()
                    }
                }
                pendingRemoveExercise = nil
            }
            Button("Cancel", role: .cancel) {
                pendingRemoveExercise = nil
            }
        } message: {
            Text(
                "Removes \(pendingRemoveExercise?.exercise?.name ?? "this exercise") and its sets from today's workout only. Your split template stays the same."
            )
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    /// Opens the first exercise that still has work to log so the gym UI is never an empty accordion.
    private func expandFirstIncompleteIfNeeded() {
        guard expandedExerciseID == nil else { return }
        guard let session = viewModel.session else { return }
        let firstIncomplete = session.orderedExercises.first { sessionExercise in
            sessionExercise.orderedSets.contains { $0.completedAt == nil }
        }
        expandedExerciseID = (firstIncomplete ?? session.orderedExercises.first)?.id
    }

    private func advanceExpansionIfNeeded(after sessionExercise: SessionExercise) {
        let stillOpen = sessionExercise.orderedSets.contains { $0.completedAt == nil }
        guard !stillOpen, let session = viewModel.session else { return }
        // Stay on a finished strength exercise so the drop-set menu under the logged set remains reachable.
        if !sessionExercise.isCardio { return }
        if let next = session.orderedExercises.first(where: { candidate in
            candidate.id != sessionExercise.id
                && candidate.orderedSets.contains(where: { $0.completedAt == nil })
        }) {
            withAnimation {
                expandedExerciseID = next.id
            }
        }
    }

    private func requestSwap(for sessionExercise: SessionExercise) {
        let hasLoggedSets = sessionExercise.sets.contains { $0.completedAt != nil }
        if hasLoggedSets {
            pendingSwapConfirm = sessionExercise
        } else {
            swapTarget = sessionExercise
        }
    }

    /// String-backed so the field can be fully cleared and retyped (Int/Double format bindings block delete).
    private func repsTextBinding(for set: SetLog) -> Binding<String> {
        Binding(
            get: { set.reps == 0 ? "" : "\(set.reps)" },
            set: { newValue in
                let digits = newValue.filter(\.isNumber)
                if digits.isEmpty {
                    set.reps = 0
                } else if let value = Int(digits) {
                    set.reps = min(max(value, 0), SetLog.maxReps)
                }
            }
        )
    }

    private func weightTextBinding(for set: SetLog) -> Binding<String> {
        Binding(
            get: {
                let shown = set.unit.convert(set.weight, to: weightUnit)
                if shown == 0 { return "" }
                if shown.rounded() == shown {
                    return String(format: "%.0f", shown)
                }
                return String(format: "%.1f", shown)
            },
            set: { newValue in
                let filtered = newValue.filter { $0.isNumber || $0 == "." || $0 == "," }
                let normalized = filtered.replacingOccurrences(of: ",", with: ".")
                if normalized.isEmpty {
                    set.weight = 0
                    set.weightUnit = weightUnit.rawValue
                    return
                }
                guard let value = Double(normalized) else { return }
                set.weight = min(max(value, 0), SetLog.maxWeight)
                set.weightUnit = weightUnit.rawValue
            }
        )
    }

    private func durationMinutesTextBinding(for set: SetLog) -> Binding<String> {
        Binding(
            get: { set.durationMinutes == 0 ? "" : "\(set.durationMinutes)" },
            set: { newValue in
                let digits = newValue.filter(\.isNumber)
                if digits.isEmpty {
                    set.durationMinutes = 0
                } else if let value = Int(digits) {
                    set.durationMinutes = min(max(value, 0), SetLog.maxCardioMinutes)
                }
            }
        )
    }

    private func ghosts(for sessionExercise: SessionExercise) -> [SetLog] {
        guard let id = sessionExercise.exercise?.id else { return [] }
        return ghostSetsByExercise[id] ?? []
    }

    /// Pairs a straight set with last session by working-set order, not `setNumber`.
    /// Dropset rows have no ghost. `previousWorkingSets` omits drops, so set numbers can skip.
    private func ghost(for set: SetLog, in sessionExercise: SessionExercise) -> SetLog? {
        guard !set.isDropset else { return nil }
        let straight = sessionExercise.orderedSets.filter { !$0.isDropset && !$0.isWarmup }
        guard let index = straight.firstIndex(where: { $0.id == set.id }) else { return nil }
        let previous = ghosts(for: sessionExercise)
        return previous.indices.contains(index) ? previous[index] : nil
    }

    private func ghostCaption(for sessionExercise: SessionExercise) -> String? {
        let sets = ghosts(for: sessionExercise)
        guard let exercise = sessionExercise.exercise else { return nil }
        if exercise.isCardio {
            guard let last = sets.first(where: { $0.hasLoggedDuration }) else { return nil }
            return "Last: \(CardioFormat.minutesLabel(last.durationSeconds ?? 0))"
        }
        guard let best = SetLog.heaviest(sets, in: weightUnit) else { return nil }
        let weight = best.unit.convert(best.weight, to: weightUnit)
        return String(format: "Last: %.0f %@ × %d", weight, weightUnit.abbreviation, best.reps)
    }

    private func reloadGhosts() {
        var map: [UUID: [SetLog]] = [:]
        for sessionExercise in viewModel.session?.orderedExercises ?? [] {
            guard let id = sessionExercise.exercise?.id, map[id] == nil else { continue }
            map[id] = viewModel.previousWorkingSets(for: sessionExercise.exercise, context: modelContext)
        }
        ghostSetsByExercise = map
    }

    private func sessionContent(_ session: WorkoutSession) -> some View {
        List {
            Section {
                HStack {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        Label(
                            DurationFormat.string(from: SessionViewModel.elapsed(since: session.checkedInAt, now: timeline.date)),
                            systemImage: "timer"
                        )
                    }
                    Spacer()
                    if session.totalVolume(in: weightUnit) > 0 {
                        Text(String(format: "%.0f %@", session.totalVolume(in: weightUnit), weightUnit.abbreviation))
                            .foregroundStyle(.secondary)
                    } else if session.totalCardioSeconds > 0 {
                        Text(CardioFormat.minutesLabel(session.totalCardioSeconds))
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .listRowBackground(GymTheme.card)
            }

            ForEach(session.orderedExercises, id: \.id) { exercise in
                exerciseSection(exercise)
            }

            Section {
                Button {
                    showAddExercise = true
                } label: {
                    Label("Add Exercise", systemImage: "plus.circle.fill")
                        .foregroundStyle(GymTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .listRowBackground(GymTheme.card)
            } footer: {
                Text("Adds to today's workout only. Your preset split is unchanged.")
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .gymVerticalScroll()
        .gymColumn()
    }

    private func exerciseSection(_ sessionExercise: SessionExercise) -> some View {
        let isExpanded = expandedExerciseID == sessionExercise.id
        let isCardio = sessionExercise.isCardio
        let ghost = ghostCaption(for: sessionExercise)

        return Section {
            HStack(spacing: 8) {
                Button {
                    withAnimation {
                        expandedExerciseID = isExpanded ? nil : sessionExercise.id
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(sessionExercise.exercise?.name ?? "Exercise")
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(sessionExercise.plannedSetsRepsLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let ghost {
                                    Text(ghost)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        Spacer()
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)

                Button {
                    requestSwap(for: sessionExercise)
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(GymTheme.info)
                        .frame(width: 44, height: 44)
                        .background(GymTheme.cardElevated, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Replace \(sessionExercise.exercise?.name ?? "exercise")")

                if (viewModel.session?.exercises.count ?? 0) > 1 {
                    Button {
                        pendingRemoveExercise = sessionExercise
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(GymTheme.danger)
                            .frame(width: 44, height: 44)
                            .background(GymTheme.cardElevated, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(sessionExercise.exercise?.name ?? "exercise")")
                }
            }
            .listRowBackground(GymTheme.card)
            .contextMenu {
                Button {
                    requestSwap(for: sessionExercise)
                } label: {
                    Label(
                        "Replace \(sessionExercise.exercise?.name ?? "Exercise")",
                        systemImage: "arrow.triangle.2.circlepath"
                    )
                }
                if (viewModel.session?.exercises.count ?? 0) > 1 {
                    Button(role: .destructive) {
                        pendingRemoveExercise = sessionExercise
                    } label: {
                        Label("Remove from Today", systemImage: "minus.circle")
                    }
                }
            }

            if isExpanded {
                ForEach(sessionExercise.orderedSets, id: \.id) { set in
                    if isCardio {
                        cardioSetRow(set, sessionExercise: sessionExercise)
                            .listRowBackground(GymTheme.cardElevated)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            strengthSetRow(set, sessionExercise: sessionExercise)
                            if showsDropsetMenu(for: set, in: sessionExercise) {
                                dropsetMenu(for: set, sessionExercise: sessionExercise)
                            }
                        }
                        .listRowBackground(strengthSetRowBackground(set, sessionExercise: sessionExercise))
                    }
                }

                if !isCardio {
                    addSetButton(for: sessionExercise)
                        .listRowBackground(GymTheme.card)
                }
            }
        }
    }

    private func addSetButton(for sessionExercise: SessionExercise) -> some View {
        Button {
            viewModel.addSet(to: sessionExercise, weightUnit: weightUnit, context: modelContext)
        } label: {
            Label("Add Set", systemImage: "plus.circle.fill")
                .foregroundStyle(GymTheme.accent)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add Set")
        .accessibilityHint("Adds another working set to this exercise")
    }

    /// Drop sets are offered only after that set is logged, nested under the last set in its chain.
    private func showsDropsetMenu(for set: SetLog, in sessionExercise: SessionExercise) -> Bool {
        guard set.completedAt != nil, !set.isWarmup else { return false }
        let ordered = sessionExercise.orderedSets
        guard let index = ordered.firstIndex(where: { $0.id == set.id }) else { return false }
        let nextIsDrop = index + 1 < ordered.count && ordered[index + 1].isDropset
        return !nextIsDrop
    }

    private func dropsetMenu(for set: SetLog, sessionExercise: SessionExercise) -> some View {
        Menu {
            Button {
                viewModel.addDropset(
                    after: set,
                    to: sessionExercise,
                    weightUnit: weightUnit,
                    context: modelContext
                )
            } label: {
                Label("Add Drop Set", systemImage: "arrow.down.right")
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.turn.down.right")
                    .foregroundStyle(Color.brandAccentBright)
                    .accessibilityHidden(true)
                Text("Drop set")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.brandAccentBright)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.leading, set.isDropset ? 28 : 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Drop set options for set \(set.setNumber)")
        .accessibilityHint("Opens the option to add a lighter drop set nested under this set.")
    }

    private func cardioSetRow(_ set: SetLog, sessionExercise: SessionExercise) -> some View {
        @Bindable var set = set
        return VStack(alignment: .leading, spacing: GymLayout.Logging.rowSpacing) {
            HStack(spacing: 8) {
                Text("Duration")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                if set.completedAt != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(GymTheme.accent)
                        .emphasizeOnAppear()
                        .accessibilityHidden(true)
                }
            }

            setLoggingControls(
                primary: metricField(
                    title: "Minutes",
                    accessibilityLabel: "Minutes",
                    text: durationMinutesTextBinding(for: set),
                    keyboard: .numberPad
                ),
                logged: set.completedAt != nil,
                canLog: set.isValidToLog(isCardio: true)
            ) {
                hideKeyboard()
                viewModel.markSetComplete(set, for: sessionExercise, context: modelContext)
                advanceExpansionIfNeeded(after: sessionExercise)
            }
        }
        .padding(.vertical, GymLayout.Logging.rowVerticalPadding)
        .listRowInsets(GymLayout.Logging.rowInsets)
    }

    @ViewBuilder
    private func strengthSetRowBackground(_ set: SetLog, sessionExercise: SessionExercise) -> some View {
        let ghost = ghost(for: set, in: sessionExercise)
        let regressed = set.completedAt != nil
            && set.isRegression(
                previousInSession: nil,
                ghostSet: ghost,
                displayUnit: weightUnit
            )

        if regressed {
            ZStack {
                GymTheme.cardElevated
                LinearGradient(
                    colors: [GymTheme.danger.opacity(0.25), Color.clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        } else {
            GymTheme.cardElevated
        }
    }

    private func isLighterThanLastSession(_ set: SetLog, sessionExercise: SessionExercise) -> Bool {
        guard set.completedAt != nil else { return false }
        return set.isRegression(
            previousInSession: nil,
            ghostSet: ghost(for: set, in: sessionExercise),
            displayUnit: weightUnit
        )
    }

    private func strengthSetRow(_ set: SetLog, sessionExercise: SessionExercise) -> some View {
        @Bindable var set = set
        let ghost = ghost(for: set, in: sessionExercise)
        let ghostLine: String? = {
            guard let ghost, !ghost.hasLoggedDuration else { return nil }
            return String(
                format: "Prev  %.0f %@ × %d",
                ghost.unit.convert(ghost.weight, to: weightUnit),
                weightUnit.abbreviation,
                ghost.reps
            )
        }()
        let headerLabel: String = {
            var parts = ["Set \(set.setNumber)"]
            if set.isDropset { parts.append("dropset") }
            if set.isWarmup { parts.append("warm-up") }
            if let ghostLine { parts.append(ghostLine) }
            return parts.joined(separator: ", ")
        }()

        return VStack(alignment: .leading, spacing: GymLayout.Logging.rowSpacing) {
            HStack(spacing: 8) {
                Text("Set \(set.setNumber)")
                    .font(.subheadline.weight(.semibold))
                if set.isWarmup {
                    Text("W")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.3), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .accessibilityHidden(true)
                }
                if set.isDropset {
                    Label("Drop", systemImage: "arrow.down.right")
                        .font(.caption2.weight(.bold))
                        .labelStyle(.titleAndIcon)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.3), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .accessibilityHidden(true)
                }
                if let ghostLine {
                    Text(ghostLine)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 8)
                if set.completedAt != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(GymTheme.accent)
                        .emphasizeOnAppear()
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(headerLabel)

            if isLighterThanLastSession(set, sessionExercise: sessionExercise) {
                Text("Lighter than last session")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(GymTheme.danger)
                    .accessibilityLabel("Lighter than last session")
            }

            setLoggingControls(
                primary: metricField(
                    title: "Weight (\(weightUnit.abbreviation))",
                    accessibilityLabel: "Weight",
                    text: weightTextBinding(for: set),
                    keyboard: .decimalPad
                ),
                secondary: metricField(
                    title: "Reps",
                    accessibilityLabel: "Reps",
                    text: repsTextBinding(for: set),
                    keyboard: .numberPad
                ),
                accessory: rpeField(for: set),
                logged: set.completedAt != nil,
                canLog: set.isValidToLog(isCardio: false)
            ) {
                hideKeyboard()
                viewModel.markSetComplete(set, for: sessionExercise, context: modelContext)
                advanceExpansionIfNeeded(after: sessionExercise)
            }
        }
        .padding(.leading, set.isDropset ? 16 : 0)
        .padding(.vertical, GymLayout.Logging.rowVerticalPadding)
        .listRowInsets(GymLayout.Logging.rowInsets)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                viewModel.removeSet(set, from: sessionExercise, context: modelContext)
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }

    private var summaryView: some View {
        GeometryReader { geo in
            ZStack {
                // Atmospheric backdrop — soft radial glow behind the mascot.
                RadialGradient(
                    colors: [
                        Color.brandAccent.opacity(0.22),
                        Color.brandAccent.opacity(0.06),
                        GymTheme.background
                    ],
                    center: .top,
                    startRadius: 40,
                    endRadius: max(geo.size.height * 0.55, 280)
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        WorkoutVictoryStage(prCount: viewModel.summaryPRCount)
                            .padding(.top, 12)

                        summaryStatsBlock
                            .padding(.horizontal, 24)

                        if viewModel.shouldOfferSaveWorkout {
                            if viewModel.workoutSaveCompleted {
                                Label("Saved to My Workouts", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(GymTheme.accent)
                                    .padding(.horizontal, 24)
                            } else {
                                Button {
                                    saveWorkoutName = viewModel.suggestedWorkoutName
                                    showSaveWorkoutAlert = true
                                } label: {
                                    Label("Save for Later", systemImage: "square.and.arrow.down")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 16)
                                }
                                .buttonStyle(.bordered)
                                .tint(GymTheme.accent)
                                .padding(.horizontal, 24)
                            }
                        }

                        Spacer(minLength: 12)

                        Button {
                            viewModel.showSummary = false
                            viewModel.session = nil
                            dismiss()
                        } label: {
                            Text("Done")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(GymTheme.accent)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 28)
                    }
                    .frame(maxWidth: GymLayout.readableMaxWidth)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .gymVerticalScroll()
            }
        }
        .alert("Save Workout", isPresented: $showSaveWorkoutAlert) {
            TextField("Workout name", text: $saveWorkoutName)
            Button("Save") {
                viewModel.saveSessionAsTemplate(name: saveWorkoutName, context: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Save this workout to My Workouts so you can run it again anytime.")
        }
    }

    private var summaryStatsBlock: some View {
        VStack(spacing: 0) {
            summaryRow("Duration", DurationFormat.string(from: viewModel.summaryDuration))
            summaryDivider
            if viewModel.summaryVolume > 0 {
                summaryRow(
                    "Volume",
                    String(format: "%.0f %@", viewModel.summaryVolume, weightUnit.abbreviation)
                )
                summaryDivider
            }
            if let session = viewModel.session, session.totalCardioSeconds > 0 {
                summaryRow("Cardio", CardioFormat.minutesLabel(session.totalCardioSeconds))
                summaryDivider
            }
            summaryRow("PRs", "\(viewModel.summaryPRCount)")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(GymTheme.card.opacity(0.85))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.brandAccent.opacity(0.22), lineWidth: 1)
                }
        )
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
            .padding(.vertical, 10)
    }

    /// Prefer one control row when width allows; stack Log only when Dynamic Type / narrow width forces it.
    @ViewBuilder
    private func setLoggingControls<Primary: View, Secondary: View, Accessory: View>(
        primary: Primary,
        secondary: Secondary,
        accessory: Accessory,
        logged: Bool,
        canLog: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let spacing = GymLayout.Logging.controlSpacing
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: spacing) {
                primary.frame(maxWidth: 120)
                secondary.frame(maxWidth: 72)
                accessory
                logControl(logged: logged, enabled: logged || canLog, expands: false, action: action)
            }
            VStack(alignment: .leading, spacing: spacing) {
                HStack(alignment: .bottom, spacing: spacing) {
                    primary.frame(maxWidth: .infinity)
                    secondary.frame(maxWidth: .infinity)
                    accessory
                }
                logControl(logged: logged, enabled: logged || canLog, expands: true, action: action)
            }
        }
    }

    @ViewBuilder
    private func setLoggingControls<Primary: View>(
        primary: Primary,
        logged: Bool,
        canLog: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let spacing = GymLayout.Logging.controlSpacing
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: spacing) {
                primary.frame(maxWidth: 140)
                logControl(logged: logged, enabled: logged || canLog, expands: false, action: action)
            }
            VStack(alignment: .leading, spacing: spacing) {
                primary.frame(maxWidth: .infinity)
                logControl(logged: logged, enabled: logged || canLog, expands: true, action: action)
            }
        }
    }

    private func loggingFieldChrome() -> some View {
        RoundedRectangle(cornerRadius: GymLayout.Logging.fieldCornerRadius, style: .continuous)
            .fill(GymTheme.card)
            .overlay {
                RoundedRectangle(cornerRadius: GymLayout.Logging.fieldCornerRadius, style: .continuous)
                    .strokeBorder(Color.border, lineWidth: 1)
            }
    }

    private func metricField(
        title: String,
        accessibilityLabel: String,
        text: Binding<String>,
        keyboard: UIKeyboardType
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            TextField("0", text: text)
                .keyboardType(keyboard)
                .font(.body.monospacedDigit().weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: GymLayout.Logging.fieldMinHeight)
                .background { loggingFieldChrome() }
                .accessibilityLabel(accessibilityLabel)
        }
    }

    private func logControl(logged: Bool, enabled: Bool, expands: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(logged ? "Done" : "Log")
                .font(.subheadline.weight(.bold))
                .frame(
                    minWidth: 64,
                    maxWidth: expands ? .infinity : nil,
                    minHeight: GymLayout.Logging.fieldMinHeight
                )
                .padding(.horizontal, 12)
                .background(
                    logged ? GymTheme.accent.opacity(0.35) : GymTheme.accent,
                    in: RoundedRectangle(cornerRadius: GymLayout.Logging.controlCornerRadius, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: GymLayout.Logging.controlCornerRadius, style: .continuous)
                        .strokeBorder(
                            logged ? Color.brandAccentBright.opacity(0.45) : Color.border,
                            lineWidth: 1
                        )
                }
                .foregroundStyle(logged ? Color.primary : Color.white)
        }
        .buttonStyle(BounceButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    private func rpeField(for set: SetLog) -> some View {
        @Bindable var set = set
        // Compact menu (not wheel) so one set stays short while keeping a 44pt target.
        return VStack(alignment: .leading, spacing: 2) {
            Text("RPE")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Picker(
                "RPE",
                selection: Binding(
                    get: { set.rpe ?? 0 },
                    set: { set.rpe = $0 == 0 ? nil : $0 }
                )
            ) {
                Text("—").tag(0)
                ForEach(1...10, id: \.self) { value in
                    Text("\(value)").tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(minWidth: 52, minHeight: GymLayout.Logging.fieldMinHeight)
            .background { loggingFieldChrome() }
            .accessibilityLabel("RPE")
            .accessibilityValue(set.rpe.map(String.init) ?? "None")
        }
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(.primary)
        }
        .padding(.vertical, 4)
    }
}

extension SessionExercise: Identifiable {}

#Preview("Active session logging") {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    let session = WorkoutSession(status: .inProgress)
    let exercise = Exercise(
        name: "Bench Press",
        muscleGroup: MuscleGroup.chest.rawValue,
        equipment: EquipmentType.barbell.rawValue,
        movementPattern: MovementPattern.push.rawValue
    )
    let sessionExercise = SessionExercise(order: 0, plannedSets: 3, session: session, exercise: exercise)
    let set1 = SetLog(setNumber: 1, weight: 185, reps: 8, completedAt: .now, sessionExercise: sessionExercise)
    let drop = SetLog(
        setNumber: 2,
        weight: 150,
        reps: 0,
        isDropset: true,
        completedAt: nil,
        sessionExercise: sessionExercise
    )
    sessionExercise.sets = [set1, drop]
    session.exercises = [sessionExercise]
    container.mainContext.insert(exercise)
    container.mainContext.insert(session)

    return NavigationStack {
        ActiveSessionView(session: session, viewModel: SessionViewModel(session: session))
    }
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
