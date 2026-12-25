import SwiftUI
import SwiftData

/// Per-lift multi-metric dashboard.
struct LiftDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue

    var exercise: Exercise?

    @State private var metrics: [ProgressCalculator.SessionMetrics] = []
    @State private var status: ProgressStatus = .insufficientData
    @State private var prEvents: [ProgressCalculator.PREvent] = []
    @State private var sessionExercises: [SessionExercise] = []
    @State private var expandedSessionID: UUID?

    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }

    var body: some View {
        ScrollView {
            GymPage {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    muscleCard
                    progressAnswers

                    chartCard {
                        E1RMTrendChart(
                            metrics: metrics,
                            prDates: Set(prEvents.filter { $0.kind == .e1RM || $0.kind == .weight }.map {
                                Calendar.current.startOfDay(for: $0.date)
                            }),
                            unitAbbreviation: weightUnit.abbreviation
                        )
                    }

                    chartCard {
                        VolumeLoadChart(metrics: metrics, unitAbbreviation: weightUnit.abbreviation)
                    }

                    chartCard {
                        RepRangeChart(metrics: metrics)
                    }

                    prTimeline
                    sessionLog
                }
            }
        }
        .gymVerticalScroll()
        .background(GymTheme.background.ignoresSafeArea())
        .navigationTitle(exercise?.name ?? "Lift")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reload() }
        .onChange(of: weightUnitRaw) { _, _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: WorkoutDataChange.notification)) { _ in
            reload()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProgressStatusBadge(status: status)
            Text(PlateauDetectionService.suggestion(for: status))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Target muscles for this lift, drawn on a front and back figure.
    private var muscleCard: some View {
        LiftBodyHeatmapView(exercise: exercise)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Three answers before the charts: strength, volume, and consistency.
    private var progressAnswers: some View {
        let ordered = metrics.sorted { $0.date < $1.date }
        let latest = ordered.last
        let previous = ordered.dropLast().last
        let weeks = LiftVolumeWeek.lastWeeks(4, metrics: metrics)
        let weeksTrained = weeks.filter { $0.sessionCount > 0 }.count
        let sessionsThisMonth = weeks.reduce(0) { $0 + $1.sessionCount }

        return VStack(alignment: .leading, spacing: 16) {
            answerRow(
                title: "Strength",
                value: latest.map { String(format: "%.0f %@", $0.estimatedOneRepMax, weightUnit.abbreviation) } ?? "—",
                detail: strengthDetail(latest: latest, previous: previous)
            )
            answerRow(
                title: "Volume",
                value: latest.map { "\(VolumeLoadChart.compactVolume($0.volumeLoad)) \(weightUnit.abbreviation)" } ?? "—",
                detail: volumeDetail(latest: latest, previous: previous)
            )
            answerRow(
                title: "Consistency",
                value: metrics.isEmpty ? "—" : "\(sessionsThisMonth) sessions",
                detail: metrics.isEmpty
                    ? "Log this lift to see how regularly you train it."
                    : "Trained in \(weeksTrained) of the last 4 weeks."
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func answerRow(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(GymChartPalette.primary)
                .textCase(.uppercase)
            Text(value)
                .font(.title3.monospacedDigit().weight(.semibold))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func strengthDetail(
        latest: ProgressCalculator.SessionMetrics?,
        previous: ProgressCalculator.SessionMetrics?
    ) -> String {
        guard let latest else { return "Estimated 1RM appears after you log this lift." }
        guard let previous else { return "Estimated 1RM from your latest session." }
        let delta = latest.estimatedOneRepMax - previous.estimatedOneRepMax
        if abs(delta) < 0.5 { return "Estimated 1RM is flat versus the session before." }
        let direction = delta > 0 ? "up" : "down"
        return "Estimated 1RM \(direction) \(String(format: "%.0f", abs(delta))) \(weightUnit.abbreviation) versus the session before."
    }

    private func volumeDetail(
        latest: ProgressCalculator.SessionMetrics?,
        previous: ProgressCalculator.SessionMetrics?
    ) -> String {
        guard latest != nil else { return "Volume is weight × reps for this lift." }
        guard let latest, let previous else { return "Weight × reps from your latest session." }
        let delta = latest.volumeLoad - previous.volumeLoad
        if abs(delta) < 1 { return "Same volume as the session before." }
        let direction = delta > 0 ? "Up" : "Down"
        return "\(direction) \(VolumeLoadChart.compactVolume(abs(delta))) \(weightUnit.abbreviation) versus the session before."
    }

    private var prTimeline: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("PR Timeline")
                .font(.title3.bold())
            if prEvents.isEmpty {
                emptyCard(
                    symbol: "trophy",
                    title: "No personal records yet",
                    message: "Log a workout and beat a previous best to start your PR timeline."
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(prEvents.reversed()) { event in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(event.kind.displayName)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(GymTheme.warning)
                                Text(event.label)
                                    .font(.subheadline.weight(.bold))
                                Text(event.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(16)
                            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
            }
        }
    }

    private var sessionLog: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Session Log")
                .font(.title3.bold())
            if sessionExercises.isEmpty {
                emptyCard(
                    symbol: "list.bullet.clipboard",
                    title: "No sessions yet",
                    message: "Log a workout with this lift to see each session here."
                )
            }
            ForEach(sessionExercises.reversed(), id: \.id) { se in
                DisclosureGroup(
                    isExpanded: Binding(
                        get: { expandedSessionID == se.id },
                        set: { expandedSessionID = $0 ? se.id : nil }
                    )
                ) {
                    ForEach(se.loggedWorkingSets, id: \.id) { set in
                        Text(SetLogFormat.line(for: set, weightUnit: weightUnit) + (set.isWarmup ? " (W)" : ""))
                            .accessibilityLabel(
                                SetLogFormat.line(for: set, weightUnit: weightUnit)
                                    + (set.isWarmup ? ", warm-up" : "")
                                    + (set.isDropset ? ", dropset" : "")
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 2)
                    }
                } label: {
                    HStack {
                        Text((se.session?.checkedInAt ?? .now).formatted(date: .abbreviated, time: .omitted))
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if se.isCardio, se.totalCardioSeconds > 0 {
                            Text(CardioFormat.minutesLabel(se.totalCardioSeconds))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(String(format: "%.0f vol", ProgressCalculator.volumeLoad(for: se, displayUnit: weightUnit)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
                .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private func emptyCard(symbol: String, title: String, message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func chartCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func reload() {
        guard let exercise else { return }
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.statusRaw == "completed" },
            sortBy: [SortDescriptor(\.checkedInAt)]
        )
        let sessions = (try? modelContext.fetch(descriptor)) ?? []
        sessionExercises = ProgressCalculator.completedSessionExercises(for: exercise, in: sessions)
        metrics = ProgressCalculator.metrics(for: sessionExercises, displayUnit: weightUnit)
        status = PlateauDetectionService.status(from: metrics)
        prEvents = ProgressCalculator.prTimeline(from: metrics, displayUnit: weightUnit)
    }
}

#Preview("Lift detail") {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    let exercise = Exercise(
        name: "Bench Press",
        muscleGroup: MuscleGroup.chest.rawValue,
        equipment: EquipmentType.barbell.rawValue,
        movementPattern: MovementPattern.push.rawValue,
        secondaryMuscleGroups: [MuscleGroup.shoulders.rawValue, MuscleGroup.triceps.rawValue],
        emphasisRegion: MuscleEmphasis.midChest.rawValue
    )
    container.mainContext.insert(exercise)
    return NavigationStack {
        LiftDetailView(exercise: exercise)
    }
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
