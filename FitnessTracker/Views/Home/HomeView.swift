import SwiftUI
import SwiftData

/// Today's workout, streak, and Start / Resume session.
struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(filter: #Predicate<WorkoutSplit> { $0.isActive == true })
    private var queriedActiveSplits: [WorkoutSplit]
    @Query(sort: \WorkoutSession.checkedInAt, order: .reverse)
    private var queriedSessions: [WorkoutSession]
    @Query(filter: #Predicate<WorkoutTemplate> { $0.isCustom == true }, sort: \WorkoutTemplate.name)
    private var queriedCustomTemplates: [WorkoutTemplate]
    private var activeSplits: [WorkoutSplit] { queriedActiveSplits.filter { AccountScope.shows($0.ownerUID) } }
    private var sessions: [WorkoutSession] { queriedSessions.filter { AccountScope.shows($0.ownerUID) } }
    private var customTemplates: [WorkoutTemplate] { queriedCustomTemplates.filter { AccountScope.shows($0.ownerUID) } }

    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue
    @State private var showingSettings = false
    @State private var navigateToSession = false
    @State private var sessionVM = SessionViewModel()
    @State private var showingTemplatePicker = false
    @State private var showingSplitPicker = false
    @State private var cardsVisible = false

    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }
    private var activeSplit: WorkoutSplit? { activeSplits.first }
    private var inProgressSessions: [WorkoutSession] {
        sessions.filter { $0.status == .inProgress && !$0.isDeleted }
    }

    /// Templates explicitly assigned to today's weekday. Unassigned days stay rest days.
    private var todaysTemplates: [WorkoutTemplate] {
        guard let split = activeSplit else { return [] }
        let weekday = Calendar.current.component(.weekday, from: .now)
        return split.orderedTemplates.filter { $0.assignedWeekdays.contains(weekday) }
    }

    private var completedThisWeek: Int {
        let bounds = ProgressCalculator.weekBounds()
        return sessions.filter {
            $0.status == .completed
            && $0.checkedInAt >= bounds.start
            && $0.checkedInAt < bounds.end
        }.count
    }

    private var streak: TrainingStreak.Result {
        let calendar = Calendar.current
        let completedDays = Set(
            sessions
                .filter { $0.status == .completed && $0.hasLoggedWork }
                .map { calendar.startOfDay(for: $0.checkedInAt) }
        )
        let assigned = Set(activeSplit?.orderedTemplates.flatMap(\.assignedWeekdays) ?? [])
        return TrainingStreak.count(completedDays: completedDays, assignedWeekdays: assigned, today: .now, calendar: calendar)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                GymPage {
                    if horizontalSizeClass == .regular {
                        regularDashboard
                    } else {
                        compactDashboard
                    }
                }
            }
            .gymVerticalScroll()
            .azarArcWatermark()
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle("Home")
            .onAppear {
                sessionVM.releaseIfDeleted()
                sessionVM.closeAbandonedSessions(in: modelContext)
                guard !cardsVisible else { return }
                withAnimation(reduceMotion ? .linear(duration: 0) : .spring(response: 0.45, dampingFraction: 0.78).delay(0.08)) {
                    cardsVisible = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: WorkoutDataChange.notification)) { _ in
                sessionVM.releaseIfDeleted()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showingSettings) {
                NavigationStack {
                    SettingsView()
                }
                .presentationDetents([.medium, .large])
                .gymScrollingSheet()
                .presentationCornerRadius(24)
            }
            .sheet(isPresented: $showingTemplatePicker) {
                templatePicker
                    .presentationDetents([.medium, .large])
                    .gymScrollingSheet()
                    .presentationCornerRadius(24)
            }
            .navigationDestination(isPresented: $showingSplitPicker) {
                SplitPickerView()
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
        }
    }

    private var compactDashboard: some View {
        VStack(alignment: .leading, spacing: 16) {
            statsRow
            inProgressBanners
            todayCard
        }
    }

    /// Stats sit beside today's workout so the primary action stays in the reading column.
    private var regularDashboard: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 16) {
                animatedStat(delay: 0.05, title: "Streak", value: "\(streak.count)", subtitle: streak.unit)
                animatedStat(delay: 0.12, title: "This Week", value: "\(completedThisWeek)", subtitle: "workouts")
            }
            .frame(minWidth: 168, idealWidth: 200, maxWidth: 240)

            VStack(alignment: .leading, spacing: 16) {
                inProgressBanners
                todayCard
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var inProgressBanners: some View {
        ForEach(inProgressSessions, id: \.id) { inProgress in
            resumeBanner(inProgress)
        }
    }

    private var statsRow: some View {
        HStack(spacing: 8) {
            animatedStat(delay: 0.05, title: "Streak", value: "\(streak.count)", subtitle: streak.unit)
            animatedStat(delay: 0.12, title: "This Week", value: "\(completedThisWeek)", subtitle: "workouts")
        }
    }

    private func animatedStat(delay: Double, title: String, value: String, subtitle: String) -> some View {
        statCard(title: title, value: value, subtitle: subtitle)
            .opacity(cardsVisible ? 1 : 0)
            .offset(y: cardsVisible ? 0 : 18)
            .animation(
                reduceMotion ? .linear(duration: 0) : .spring(response: 0.42, dampingFraction: 0.75).delay(delay),
                value: cardsVisible
            )
    }

    private func statCard(title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(GymTheme.accent)
                .lineLimit(2)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                showingSplitPicker = true
            } label: {
                HStack(spacing: 6) {
                    Text(activeSplit?.name ?? "No active split")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.accent)
                        .textCase(.uppercase)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GymTheme.accent.opacity(0.8))
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(activeSplit == nil ? "Choose a split" : "Change split, \(activeSplit?.name ?? "")")
            .accessibilityHint("Opens your training plan and weekday assignments")

            if !todaysTemplates.isEmpty {
                ForEach(todaysTemplates, id: \.id) { template in
                    Text(template.name)
                        .font(.title.bold())
                    Text(exerciseList(template))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Button {
                        start(template: template)
                    } label: {
                        Label("Start Workout", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(BounceButtonStyle())
                    .buttonStyle(.borderedProminent)
                    .tint(GymTheme.accent)
                    .disabled(!inProgressSessions.isEmpty)
                }

                Button {
                    showingSplitPicker = true
                } label: {
                    Text("Wrong day? Change plan or weekdays")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GymTheme.accent)
                }
                .buttonStyle(.plain)
            } else if activeSplit == nil {
                Text("No training plan")
                    .font(.title.bold())
                Text("Choose a split so Home knows which workout is today. You can also change it anytime under Workouts → Active Split.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button {
                    showingSplitPicker = true
                } label: {
                    Label("Choose a Split", systemImage: "calendar")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(BounceButtonStyle())
                .buttonStyle(.borderedProminent)
                .tint(GymTheme.accent)
            } else {
                Text("Rest Day")
                    .font(.title.bold())
                Text("No workout scheduled for today. Pick a custom workout, or change which days this plan uses.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button {
                    showingTemplatePicker = true
                } label: {
                    Label("Choose a Workout", systemImage: "list.bullet")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(BounceButtonStyle())
                .buttonStyle(.borderedProminent)
                .tint(GymTheme.accent)

                Button {
                    showingSplitPicker = true
                } label: {
                    Text("Change plan or weekdays")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GymTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        .opacity(cardsVisible ? 1 : 0)
        .offset(y: cardsVisible ? 0 : 18)
        .animation(
            reduceMotion ? .linear(duration: 0) : .spring(response: 0.42, dampingFraction: 0.75).delay(0.20),
            value: cardsVisible
        )
    }

    private func resumeBanner(_ session: WorkoutSession) -> some View {
        Button {
            sessionVM.resume(session)
            navigateToSession = true
        } label: {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Workout in progress")
                        .font(.headline)
                    Text(session.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        Text(DurationFormat.string(from: SessionViewModel.elapsed(since: session.checkedInAt, now: timeline.date)) + " elapsed")
                            .font(.caption)
                            .foregroundStyle(GymTheme.info)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("Resume")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(GymTheme.accent, in: RoundedRectangle(cornerRadius: 10))
            }
            .padding(16)
            .background(GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(BounceButtonStyle())
        .opacity(cardsVisible ? 1 : 0)
        .offset(y: cardsVisible ? 0 : 18)
        .animation(
            reduceMotion ? .linear(duration: 0) : .spring(response: 0.42, dampingFraction: 0.75).delay(0.16),
            value: cardsVisible
        )
        .accessibilityLabel("Resume \(session.displayName)")
    }

    private var templatePicker: some View {
        NavigationStack {
            List {
                if let split = activeSplit {
                    Section("Split days") {
                        ForEach(split.orderedTemplates, id: \.id) { template in
                            Button(template.name) {
                                showingTemplatePicker = false
                                start(template: template)
                            }
                        }
                    }
                }
                if !customTemplates.isEmpty {
                    Section("My Workouts") {
                        ForEach(customTemplates, id: \.id) { template in
                            Button(template.name) {
                                showingTemplatePicker = false
                                start(template: template)
                            }
                        }
                    }
                }
            }
            .gymVerticalScroll()
            .navigationTitle("Start Workout")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingTemplatePicker = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func exerciseList(_ template: WorkoutTemplate) -> String {
        let names = template.orderedExercises.prefix(5).compactMap { $0.exercise?.name }
        guard !names.isEmpty else { return "\(template.orderedExercises.count) exercises" }
        let more = template.orderedExercises.count > 5 ? " +\(template.orderedExercises.count - 5)" : ""
        return names.joined(separator: " · ") + more
    }

    private func start(template: WorkoutTemplate) {
        guard sessionVM.checkIn(template: template, context: modelContext, weightUnit: weightUnit) else { return }
        navigateToSession = true
    }
}

/// Streak that skips planned rest days, or counts consecutive weeks when no weekdays are assigned.
enum TrainingStreak {
    struct Result: Equatable {
        var count: Int
        var unit: String
    }

    static func count(
        completedDays: Set<Date>,
        assignedWeekdays: Set<Int>,
        today: Date,
        calendar: Calendar = .current
    ) -> Result {
        let days = Set(completedDays.map { calendar.startOfDay(for: $0) })
        if assignedWeekdays.isEmpty {
            return Result(count: consecutiveWeeks(completedDays: days, today: today, calendar: calendar), unit: "weeks")
        }
        return Result(
            count: plannedDays(completedDays: days, assignedWeekdays: assignedWeekdays, today: today, calendar: calendar),
            unit: "days"
        )
    }

    private static func plannedDays(
        completedDays: Set<Date>,
        assignedWeekdays: Set<Int>,
        today: Date,
        calendar: Calendar
    ) -> Int {
        var count = 0
        var day = calendar.startOfDay(for: today)
        for _ in 0..<370 {
            let weekday = calendar.component(.weekday, from: day)
            if assignedWeekdays.contains(weekday) {
                if completedDays.contains(day) {
                    count += 1
                } else if !calendar.isDate(day, inSameDayAs: today) {
                    break
                }
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    private static func consecutiveWeeks(completedDays: Set<Date>, today: Date, calendar: Calendar) -> Int {
        guard !completedDays.isEmpty else { return 0 }
        var count = 0
        var weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? calendar.startOfDay(for: today)
        for _ in 0..<104 {
            let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
            let hit = completedDays.contains { $0 >= weekStart && $0 < weekEnd }
            if hit {
                count += 1
            } else if !calendar.isDate(weekStart, equalTo: today, toGranularity: .weekOfYear) {
                break
            }
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: weekStart) else { break }
            weekStart = previous
        }
        return count
    }
}

#Preview {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    return HomeView()
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
