import SwiftUI
import SwiftData

private enum ProgressRoute: Hashable {
    case lift(UUID)
    case muscle(MuscleGroup)
}

/// Progress landing dashboard.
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

    private var weeklySummaryStrip: some View {
        let s = viewModel.weeklySummary
        return VStack(alignment: .leading, spacing: 16) {
            Text("This Week")
                .font(.title3.bold())
            LazyVGrid(columns: summaryColumns, spacing: 8) {
                summaryChip("Volume", String(format: "%.0f", s.totalVolume))
                summaryChip("Workouts", "\(s.workoutCount)")
                summaryChip("PRs", "\(s.prCount)")
                summaryChip("Up", "\(s.trendingUp)", color: GymTheme.accent)
                summaryChip("Flat", "\(s.trendingFlat)", color: GymTheme.warning)
                summaryChip("Down", "\(s.trendingDown)", color: GymTheme.danger)
            }
        }
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    /// Two columns on the phone so labels stay full size. One row of six on iPad.
    private var summaryColumns: [GridItem] {
        let count = horizontalSizeClass == .regular ? 6 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: count)
    }

    private func summaryChip(_ title: String, _ value: String, color: Color = .primary) -> some View {
        VStack(alignment: .center, spacing: 4) {
            Text(value)
                .font(.title3.monospacedDigit().weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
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
            } else if horizontalSizeClass == .regular {
                LazyVGrid(columns: liftColumns, spacing: 16) {
                    ForEach(viewModel.liftRows) { row in
                        liftRow(row)
                    }
                }
            } else {
                VStack(spacing: 16) {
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
            HStack(alignment: .top, spacing: 8) {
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
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ProgressStatusBadge(status: row.status)
                    .fixedSize()
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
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
