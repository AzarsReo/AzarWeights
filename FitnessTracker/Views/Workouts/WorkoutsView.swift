import SwiftUI
import SwiftData

/// Custom workouts (primary) + collapsible Starter Templates drawer (secondary).
struct WorkoutsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(filter: #Predicate<WorkoutSplit> { $0.isActive == true })
    private var queriedActiveSplits: [WorkoutSplit]
    @Query(filter: #Predicate<WorkoutTemplate> { $0.isCustom == true }, sort: \WorkoutTemplate.createdAt, order: .reverse)
    private var queriedCustomTemplates: [WorkoutTemplate]
    @Query(filter: #Predicate<WorkoutTemplate> { $0.isStarterTemplate == true }, sort: \WorkoutTemplate.name)
    private var queriedStarterTemplates: [WorkoutTemplate]
    private var activeSplits: [WorkoutSplit] { queriedActiveSplits.filter { AccountScope.shows($0.ownerUID) } }
    private var customTemplates: [WorkoutTemplate] { queriedCustomTemplates.filter { AccountScope.shows($0.ownerUID) } }
    private var starterTemplates: [WorkoutTemplate] { queriedStarterTemplates.filter { AccountScope.shows($0.ownerUID) } }

    @State private var showSplitPicker = false
    @State private var showSplitBuilder = false
    @State private var builderSource: WorkoutTemplate?
    @State private var showBuilder = false
    @State private var startersExpanded = false
    @State private var sessionVM = SessionViewModel()
    @State private var navigateToSession = false
    @State private var templatePendingDelete: WorkoutTemplate?
    @State private var workoutsViewportHeight: CGFloat = 0
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue

    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }
    private var activeSplit: WorkoutSplit? { activeSplits.first }

    private var workoutColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16)
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                GymPage {
                    VStack(alignment: .leading, spacing: 24) {
                        activeSplitCard
                        myWorkoutsSection
                    }
                }
            }
            .gymVerticalScroll()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                StarterTemplatesDrawer(
                    templates: starterTemplates,
                    isExpanded: $startersExpanded,
                    onSelect: { starter in
                        builderSource = starter
                        showBuilder = true
                    },
                    onCreateSplit: {
                        showSplitBuilder = true
                    },
                    viewportHeight: workoutsViewportHeight
                )
            }
            .background(GymTheme.background.ignoresSafeArea())
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: ViewportHeightKey.self, value: proxy.size.height)
                }
            }
            .onPreferenceChange(ViewportHeightKey.self) { newHeight in
                guard abs(newHeight - workoutsViewportHeight) > 0.5 else { return }
                workoutsViewportHeight = newHeight
            }
            .navigationTitle("Workouts")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        builderSource = nil
                        showBuilder = true
                    } label: {
                        Label("New Workout", systemImage: "plus")
                    }
                    .accessibilityLabel("New Workout")
                }
            }
            .navigationDestination(isPresented: $showSplitPicker) {
                SplitPickerView()
            }
            .sheet(isPresented: $showSplitBuilder) {
                SplitBuilderView()
                    .gymScrollingSheet()
                    .presentationCornerRadius(28)
            }
            .navigationDestination(isPresented: $showBuilder) {
                TemplateBuilderView(sourceTemplate: builderSource)
            }
            .navigationDestination(isPresented: $navigateToSession) {
                if let session = sessionVM.session {
                    ActiveSessionView(session: session, viewModel: sessionVM)
                }
            }
            .saveFailureAlert(Binding(
                get: { sessionVM.saveError },
                set: { sessionVM.saveError = $0 }
            ))
            .onAppear { sessionVM.releaseIfDeleted() }
            .onReceive(NotificationCenter.default.publisher(for: WorkoutDataChange.notification)) { _ in
                sessionVM.releaseIfDeleted()
            }
            .confirmationDialog(
                "Delete this workout?",
                isPresented: Binding(
                    get: { templatePendingDelete != nil },
                    set: { if !$0 { templatePendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete Workout", role: .destructive) { deletePendingTemplate() }
                Button("Cancel", role: .cancel) { templatePendingDelete = nil }
            } message: {
                Text("Past sessions keep the workout name. The routine itself is removed from My Workouts.")
            }
        }
    }

    private var activeSplitCard: some View {
        Button {
            showSplitPicker = true
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Active Split")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.accent)
                        .textCase(.uppercase)
                    Text(activeSplit?.name ?? "None selected")
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let split = activeSplit {
                        Text("\(split.daysPerWeek) days · tap to change")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    } else {
                        Text("Tap to choose a training plan")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(BounceButtonStyle())
        .accessibilityLabel(activeSplitAccessibilityLabel)
    }

    private var activeSplitAccessibilityLabel: String {
        if let split = activeSplit {
            return "Active Split, \(split.name), \(split.daysPerWeek) days, tap to change"
        }
        return "Active Split, None selected"
    }

    private var myWorkoutsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Text("My Workouts")
                    .font(.title3.bold())
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    builderSource = nil
                    showBuilder = true
                } label: {
                    Label("New", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(GymTheme.accent)
                .accessibilityLabel("New Workout")
            }

            if customTemplates.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No custom workouts yet")
                        .font(.headline)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("Create one from scratch or pull a starter template from the drawer below.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
            } else if horizontalSizeClass == .regular {
                LazyVGrid(columns: workoutColumns, spacing: 16) {
                    ForEach(customTemplates, id: \.id) { template in
                        workoutRow(template)
                    }
                }
            } else {
                VStack(spacing: 12) {
                    ForEach(customTemplates, id: \.id) { template in
                        workoutRow(template)
                    }
                }
            }
        }
    }

    private func workoutRow(_ template: WorkoutTemplate) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(template.name)
                        .font(.headline)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("\(template.orderedExercises.count) exercises")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    guard sessionVM.checkIn(template: template, context: modelContext, weightUnit: weightUnit) else { return }
                    navigateToSession = true
                } label: {
                    Text("Start")
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(GymTheme.accent, in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(.white)
                }
                .buttonStyle(BounceButtonStyle())
                .accessibilityLabel("Start \(template.name)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        .contextMenu {
            Button {
                builderSource = template
                showBuilder = true
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button(role: .destructive) {
                templatePendingDelete = template
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func deletePendingTemplate() {
        guard let template = templatePendingDelete else { return }
        let name = template.name
        let templateID = template.id
        templatePendingDelete = nil
        if let sessions = try? modelContext.fetch(FetchDescriptor<WorkoutSession>()) {
            for session in sessions where AccountScope.shows(session.ownerUID) && session.template?.id == templateID && session.templateName.isEmpty {
                session.templateName = name
            }
        }
        AccountSyncService.noteDeleted("templates", id: template.id)
        for row in template.exercises {
            AccountSyncService.noteDeleted("templateExercises", id: row.id)
        }
        modelContext.delete(template)
        if !ModelSave.persist(modelContext) {
            modelContext.rollback()
            sessionVM.saveError = ModelSave.failureMessage
        }
    }
}

private struct ViewportHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

#Preview {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    return WorkoutsView()
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
