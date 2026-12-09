import SwiftUI
import SwiftData

private enum ProgressRoute: Hashable {
    case lift(UUID)
    case muscle(MuscleGroup)
}

/// Progress landing dashboard.
struct ProgressOverviewView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue
    @State private var viewModel = ProgressViewModel()
    @State private var path = NavigationPath()
    @AppStorage(SettingsKeys.plateauNotificationsEnabled) private var plateauAlertsEnabled = true

    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    weeklySummaryStrip

                    if plateauAlertsEnabled && !viewModel.alerts.isEmpty {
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

                    MuscleHeatmapView(
                        volumes: viewModel.muscleVolumes,
                        statuses: viewModel.muscleStatuses
                    ) { group in
                        path.append(ProgressRoute.muscle(group))
                    }

                    liftsSection
                }
                .padding(20)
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

    private var weeklySummaryStrip: some View {
        let s = viewModel.weeklySummary
        return VStack(alignment: .leading, spacing: 16) {
            Text("This Week")
                .font(.title3.bold())
            HStack(alignment: .center, spacing: 12) {
                summaryChip("Volume", String(format: "%.0f", s.totalVolume))
                summaryChip("Workouts", "\(s.workoutCount)")
                summaryChip("PRs", "\(s.prCount)")
            }
            HStack(alignment: .center, spacing: 12) {
                summaryChip("Up", "\(s.trendingUp)", color: GymTheme.accent)
                summaryChip("Flat", "\(s.trendingFlat)", color: GymTheme.warning)
                summaryChip("Down", "\(s.trendingDown)", color: GymTheme.danger)
            }
        }
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func summaryChip(_ title: String, _ value: String, color: Color = .primary) -> some View {
        VStack(alignment: .center, spacing: 4) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
        .padding(.vertical, 16)
        .padding(.horizontal, 8)
        .background(GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 16))
    }

    private var liftsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Lifts")
                .font(.title3.bold())
            if viewModel.liftRows.isEmpty {
                emptyCard(
                    symbol: viewModel.hasCardioHistory ? "figure.run" : "dumbbell",
                    title: viewModel.hasCardioHistory ? "Cardio is logged" : "No workouts yet",
                    message: viewModel.hasCardioHistory
                        ? "Strength charts appear after a workout with weight and reps."
                        : "Log a workout to unlock progress tracking."
                )
            } else {
                ForEach(viewModel.liftRows) { row in
                    Button {
                        path.append(ProgressRoute.lift(row.id))
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.exercise.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("\(row.sessionCount) sessions · e1RM \(String(format: "%.0f", row.lastE1RM)) \(weightUnit.abbreviation)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            ProgressStatusBadge(status: row.status)
                        }
                        .padding(16)
                        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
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

    private func refresh() {
        viewModel.refresh(context: modelContext, displayUnit: weightUnit)
    }
}

#Preview {
    ProgressOverviewView()
        .preferredColorScheme(.dark)
}
