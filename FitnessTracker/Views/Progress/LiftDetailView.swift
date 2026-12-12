import SwiftUI
import SwiftData

/// Per-lift multi-metric dashboard.
struct LiftDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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

                comparisonCards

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
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var comparisonCards: some View {
        let thisWeek = average(in: weekOffset(0))
        let lastWeek = average(in: weekOffset(-1))
        let fourWeek = average(in: fourWeekRange())

        return HStack(alignment: .top, spacing: horizontalSizeClass == .regular ? 16 : 8) {
            compareCard("This Week", thisWeek)
            compareCard("Last Week", lastWeek)
            compareCard("4-Wk Avg", fourWeek)
        }
    }

    private func compareCard(_ title: String, _ value: Double?) -> some View {
        VStack(alignment: .center, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(value.map { String(format: "%.0f", $0) } ?? "—")
                .font(.title3.monospacedDigit().weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text("e1RM")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
        .padding(.horizontal, 8)
        .padding(.vertical, 16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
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
                            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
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
                .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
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
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func chartCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func weekOffset(_ weeks: Int) -> (Date, Date) {
        let calendar = Calendar.current
        let bounds = ProgressCalculator.weekBounds()
        let start = calendar.date(byAdding: .weekOfYear, value: weeks, to: bounds.start) ?? bounds.start
        let end = calendar.date(byAdding: .weekOfYear, value: weeks, to: bounds.end) ?? bounds.end
        return (start, end)
    }

    private func fourWeekRange() -> (Date, Date) {
        let calendar = Calendar.current
        let end = ProgressCalculator.weekBounds().end
        let start = calendar.date(byAdding: .weekOfYear, value: -4, to: end) ?? end
        return (start, end)
    }

    private func average(in range: (Date, Date)) -> Double? {
        let values = metrics
            .filter { $0.date >= range.0 && $0.date < range.1 }
            .map(\.estimatedOneRepMax)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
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

#Preview {
    NavigationStack {
        LiftDetailView()
    }
    .preferredColorScheme(.dark)
}
