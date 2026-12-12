import SwiftUI
import SwiftData

private enum ProgressRoute: Hashable {
    case lift(UUID)
    case muscle(MuscleGroup)
}

/// Progress landing — purpose-first story, then calendar rhythm, muscle comparison, lift trends.
struct ProgressOverviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue
    @State private var viewModel = ProgressViewModel()
    @State private var path = NavigationPath()
    @AppStorage(SettingsKeys.plateauNotificationsEnabled) private var plateauAlertsEnabled = true

    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                GymPage {
                    VStack(alignment: .leading, spacing: 24) {
                        insightHeader
                        weekComparison

                        if plateauAlertsEnabled && !viewModel.alerts.isEmpty {
                            alertsSection
                        }

                        chartCard {
                            TrainingCalendarHeatmap(
                                days: viewModel.calendarDays,
                                unitAbbreviation: weightUnit.abbreviation
                            )
                        }

                        chartCard {
                            MuscleVolumeBarChart(
                                rows: viewModel.muscleBarRows,
                                unitAbbreviation: weightUnit.abbreviation
                            ) { group in
                                path.append(ProgressRoute.muscle(group))
                            }
                        }

                        liftsSection
                    }
                }
            }
            .gymVerticalScroll()
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle("Progress")
            .navigationDestination(for: ProgressRoute.self) { route in
                switch route {
                case .lift(let id):
                    if let exercise = viewModel.liftRows.first(where: { $0.id == id })?.exercise {
                        LiftDetailView(exercise: exercise)
                    } else {
                        ContentUnavailableView(
                            "Lift not found",
                            systemImage: "questionmark",
                            description: Text("This lift is not in your progress list. Go back and open a lift from a workout you have logged.")
                        )
                    }
                case .muscle(let group):
                    MuscleGroupDetailView(muscleGroup: group, viewModel: viewModel)
                }
            }
            .onAppear { refresh() }
            .onChange(of: weightUnitRaw) { _, _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: WorkoutDataChange.notification)) { _ in
                Task { @MainActor in refresh() }
            }
        }
    }

    private var insightHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This week")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GymChartPalette.primary)
                .textCase(.uppercase)
            Text(viewModel.insightHeadline)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(GymTheme.card)
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(GymChartPalette.primary.opacity(0.22), lineWidth: 1)
                }
        )
        .accessibilityElement(children: .combine)
    }

    /// Week vs prior week — labeled comparison bars (not a 6-chip dashboard).
    private var weekComparison: some View {
        let s = viewModel.weeklySummary
        let maxVolume = max(s.totalVolume, s.priorWeekVolume, 1)
        return VStack(alignment: .leading, spacing: 14) {
            Text("Volume vs last week")
                .font(.title3.bold())

            comparisonBar(
                title: "This week",
                valueLabel: String(format: "%.0f %@", s.totalVolume, weightUnit.abbreviation),
                fraction: s.totalVolume / maxVolume,
                tint: GymChartPalette.primary
            )
            comparisonBar(
                title: "Last week",
                valueLabel: String(format: "%.0f %@", s.priorWeekVolume, weightUnit.abbreviation),
                fraction: s.priorWeekVolume / maxVolume,
                tint: GymChartPalette.secondary.opacity(0.75)
            )

            HStack(spacing: 16) {
                metricPill(title: "Workouts", value: "\(s.workoutCount)", caption: "vs \(s.priorWeekWorkoutCount) prior")
                metricPill(title: "PRs", value: "\(s.prCount)", caption: "this week")
                metricPill(
                    title: "Trend",
                    value: "\(s.trendingUp)↑",
                    caption: "\(s.trendingFlat)= · \(s.trendingDown)↓"
                )
            }
        }
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func comparisonBar(
        title: String,
        valueLabel: String,
        fraction: Double,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(valueLabel)
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(GymTheme.cardElevated)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(8, geo.size.width * min(1, max(0, fraction))))
                }
            }
            .frame(height: 10)
            .accessibilityLabel("\(title): \(valueLabel)")
        }
    }

    private func metricPill(title: String, value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var alertsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Alerts")
                .font(.title3.bold())
            ForEach(viewModel.alerts.prefix(5)) { alert in
                Button {
                    if let id = alert.exerciseID {
                        path.append(ProgressRoute.lift(id))
                    } else if let group = alert.muscleGroup {
                        path.append(ProgressRoute.muscle(group))
                    }
                } label: {
                    PlateauAlertCard(
                        status: alert.status,
                        message: alert.message,
                        suggestion: alert.suggestion
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var liftsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Lifts")
                .font(.title3.bold())
            Text("Sparklines show recent e1RM direction. Open a lift for full charts.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if viewModel.liftRows.isEmpty {
                emptyCard(
                    symbol: viewModel.hasCardioHistory ? "figure.run" : "dumbbell",
                    title: viewModel.hasCardioHistory ? "Cardio is logged" : "No workouts yet",
                    message: viewModel.hasCardioHistory
                        ? "Strength charts appear after a workout with weight and reps."
                        : "Log a workout to unlock progress tracking."
                )
            } else if horizontalSizeClass == .regular {
                LazyVGrid(columns: liftColumns, spacing: 16) {
                    ForEach(viewModel.liftRows) { row in
                        liftRow(row)
                    }
                }
            } else {
                VStack(spacing: 12) {
                    ForEach(viewModel.liftRows) { row in
                        liftRow(row)
                    }
                }
            }
        }
    }

    private var liftColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16)
        ]
    }

    private func liftRow(_ row: ProgressViewModel.LiftRow) -> some View {
        Button {
            path.append(ProgressRoute.lift(row.id))
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.exercise.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(row.sessionCount) sessions · e1RM \(String(format: "%.0f", row.lastE1RM)) \(weightUnit.abbreviation)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    ProgressStatusBadge(status: row.status)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LiftSparkline(
                    values: row.sparkline,
                    accessibilityName: row.exercise.name
                )
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func chartCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

    private func refresh() {
        viewModel.refresh(context: modelContext, displayUnit: weightUnit)
    }
}

#Preview {
    ProgressOverviewView()
        .preferredColorScheme(.dark)
}
