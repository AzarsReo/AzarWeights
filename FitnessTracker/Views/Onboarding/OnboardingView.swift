import SwiftUI
import SwiftData

/// First-launch flow: pick a split, preview days, assign weekdays, land on Home.
struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var welcomeIconSize: CGFloat = 56
    @Query(sort: \WorkoutSplit.name) private var queriedSplits: [WorkoutSplit]
    private var splits: [WorkoutSplit] { queriedSplits.filter { AccountScope.shows($0.ownerUID) } }
    @AppStorage(SettingsKeys.hasCompletedOnboarding) private var hasCompletedOnboarding = false

    @State private var step = 0
    @State private var direction: Int = 1  // 1 = forward, -1 = backward
    @State private var selectedSplit: WorkoutSplit?
    /// templateID → weekday (1…7)
    @State private var weekdayAssignments: [UUID: Int] = [:]
    @State private var saveError: String?

    private let weekdaySymbols = Calendar.current.veryShortWeekdaySymbols

    /// Navigates to a step. Insertion eases out, removal eases in, both at or under 300ms.
    /// Reduce Motion keeps direction but uses an instant opacity change with no offset.
    private func go(to newStep: Int) {
        direction = newStep > step ? 1 : -1
        withAnimation(reduceMotion ? GymMotion.reduced : GymMotion.travel) {
            step = newStep
        }
    }

    private var stepTransition: AnyTransition {
        if reduceMotion {
            return .opacity.animation(GymMotion.reduced)
        }
        let insertionEdge: Edge = direction > 0 ? .trailing : .leading
        let removalEdge: Edge = direction > 0 ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: insertionEdge)
                .combined(with: .opacity)
                .animation(GymMotion.entrance),
            removal: .move(edge: removalEdge)
                .combined(with: .opacity)
                .animation(GymMotion.exit)
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case 0:
                    welcomeStep
                case 1:
                    splitPickerStep
                default:
                    dayAssignmentStep
                }
            }
            .id(step)
            .transition(stepTransition)
            .background(GymTheme.background.ignoresSafeArea())
            .saveFailureAlert($saveError)
        }
    }

    private var welcomeStep: some View {
        GeometryReader { geo in
        ScrollView {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: welcomeIconSize))
                .foregroundStyle(GymTheme.accent)
                .accessibilityHidden(true)
            Text("Fitness Tracker")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("Pick a split, log sets at the gym, and track progress. Workouts stay on this phone and are left out of backups.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: GymLayout.readableMaxWidth)
            Spacer()
            Button {
                go(to: 1)
            } label: {
                Text("Get Started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(BounceButtonStyle())
            .buttonStyle(.borderedProminent)
            .tint(GymTheme.accent)
            .frame(maxWidth: GymLayout.readableMaxWidth)
            .padding(.bottom, 32)
        }
        .padding(.horizontal, GymLayout.margin(horizontalSizeClass: horizontalSizeClass))
        .frame(maxWidth: .infinity)
        .frame(minHeight: geo.size.height)
        }
        .gymVerticalScroll()
        }
    }

    private var splitPickerStep: some View {
        VStack(spacing: 0) {
            Text("Choose your split")
                .font(.title2.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)

            Text("You can change this later in Workouts.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)

            List(splits, id: \.id) { split in
                Button {
                    selectedSplit = split
                    seedDefaultAssignments(for: split)
                    go(to: 2)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(split.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(split.splitDescription)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Text("\(split.daysPerWeek) days / week · \(split.orderedTemplates.count) workouts")
                            .font(.caption)
                            .foregroundStyle(GymTheme.accent)
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(GymTheme.card)
            }
            .scrollContentBackground(.hidden)
            .gymVerticalScroll()
        }
        .gymColumn(maxWidth: GymLayout.readableMaxWidth)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { go(to: 0) }
            }
        }
    }

    private var dayAssignmentStep: some View {
        VStack(spacing: 0) {
            if let split = selectedSplit {
                Text(split.name)
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                Text("Assign training days (optional). Leave blank to keep flexible.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)

                List {
                    ForEach(split.orderedTemplates, id: \.id) { template in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(template.name)
                                .font(.headline)
                            Text(exercisePreview(template))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)

                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 44, maximum: 56), spacing: 8)],
                                spacing: 8
                            ) {
                                dayChip(title: "—", selected: weekdayAssignments[template.id] == nil) {
                                    weekdayAssignments[template.id] = nil
                                }
                                ForEach(1...7, id: \.self) { weekday in
                                    dayChip(
                                        title: weekdaySymbols[weekday - 1],
                                        selected: weekdayAssignments[template.id] == weekday
                                    ) {
                                        for key in weekdayAssignments.keys where weekdayAssignments[key] == weekday {
                                            weekdayAssignments[key] = nil
                                        }
                                        weekdayAssignments[template.id] = weekday
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 8)
                        .listRowBackground(GymTheme.card)
                    }
                }
                .scrollContentBackground(.hidden)
                .gymVerticalScroll()

                Button {
                    finish(split: split)
                } label: {
                    Text("Start Training")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(BounceButtonStyle())
                .buttonStyle(.borderedProminent)
                .tint(GymTheme.accent)
                .padding(GymLayout.margin(horizontalSizeClass: horizontalSizeClass))
                .frame(maxWidth: GymLayout.readableMaxWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .gymColumn(maxWidth: GymLayout.readableMaxWidth)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { go(to: 1) }
            }
        }
    }

    private func dayChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44)
                .background(selected ? GymTheme.accent : GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func exercisePreview(_ template: WorkoutTemplate) -> String {
        let names = template.orderedExercises.prefix(4).compactMap { $0.exercise?.name }
        if names.isEmpty { return "No exercises yet" }
        let suffix = template.orderedExercises.count > 4 ? "…" : ""
        return names.joined(separator: " · ") + suffix
    }

    /// Default Mon–style mapping for common splits so Home has a today workout.
    private func seedDefaultAssignments(for split: WorkoutSplit) {
        weekdayAssignments.removeAll()
        // Prefer Mon=2 … Sat=7, then Sunday=1 if needed.
        let preferred = [2, 3, 4, 5, 6, 7, 1]
        for (index, template) in split.orderedTemplates.enumerated() {
            if index < preferred.count {
                weekdayAssignments[template.id] = preferred[index]
            }
        }
    }

    private func finish(split: WorkoutSplit) {
        for other in splits {
            other.isActive = false
        }
        split.isActive = true
        for template in split.templates {
            if let weekday = weekdayAssignments[template.id] {
                template.assignedWeekdays = [weekday]
            } else {
                template.assignedWeekdays = []
            }
        }
        guard ModelSave.persist(modelContext) else {
            saveError = ModelSave.failureMessage
            return
        }
        hasCompletedOnboarding = true
        AccountSession.shared.completeOnboarding()
    }
}

#Preview {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    return OnboardingView()
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
