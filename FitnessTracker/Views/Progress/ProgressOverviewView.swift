import SwiftUI
import SwiftData

private enum ProgressRoute: Hashable {
    case lift(UUID)
    case muscle(MuscleGroup)
}

/// Progress landing — one reading path: this week, volume, consistency, muscle volume, lift trends.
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

                        if plateauAlertsEnabled && !viewModel.alerts.isEmpty {
                            alertsSection
                        }

                        weekComparison

                        chartCard {
                            TrainingCalendarHeatmap(
                                days: viewModel.calendarDays,
                                takeaway: viewModel.consistencyTakeaway
                            )
                        }

                        chartCard {
                            MuscleVolumeBarChart(
                                rows: viewModel.muscleBarRows,
                                unitAbbreviation: viewModel.displayUnit.abbreviation,
                                takeaway: viewModel.muscleVolumeTakeaway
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
        ThisWeekHeroCard(
            workoutCount: viewModel.weeklySummary.workoutCount,
            volumeText: viewModel.weekInsightShowsVolume
                ? viewModel.formattedVolume(viewModel.weekVolumeAmount)
                : nil,
            unitAbbreviation: viewModel.weekVolumeUnit,
            volumePercentChange: viewModel.weekInsightVolumePercentChange,
            thisWeekVolume: viewModel.weekVolumeAmount,
            priorWeekVolume: viewModel.priorWeekVolumeAmount,
            prCount: viewModel.weeklySummary.prCount,
            supportingMessage: viewModel.weekInsightSupportingMessage,
            accessibilitySummary: viewModel.weekInsightAccessibilityLabel
        )
    }

    /// Week vs prior week — labeled comparison bars. One question: how much volume?
    private var weekComparison: some View {
        let unitsMatch = viewModel.weekUnitsMatch
        let maxVolume = unitsMatch
            ? max(viewModel.weekVolumeAmount, viewModel.priorWeekVolumeAmount, 1)
            : 1
        return VStack(alignment: .leading, spacing: 12) {
            Text("How much volume versus last week so far?")
                .font(.title3.bold())
            Text(weekComparisonDisclaimer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            comparisonBar(
                title: "This week so far",
                valueLabel: "\(viewModel.formattedVolume(viewModel.weekVolumeAmount)) \(viewModel.weekVolumeUnit)",
                fraction: unitsMatch ? viewModel.weekVolumeAmount / maxVolume : 0,
                tint: GymChartPalette.primary
            )
            comparisonBar(
                title: "Last week so far",
                valueLabel: "\(viewModel.formattedVolume(viewModel.priorWeekVolumeAmount)) \(viewModel.priorWeekVolumeUnit)",
                fraction: unitsMatch ? viewModel.priorWeekVolumeAmount / maxVolume : 0,
                tint: GymChartPalette.secondary
            )

            Text(viewModel.volumeComparisonTakeaway)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var weekComparisonDisclaimer: String {
        if viewModel.weekShowsBodyweightReps && viewModel.priorWeekShowsBodyweightReps {
            return "Logged reps."
        }
        if !viewModel.weekUnitsMatch, viewModel.weekVolumeAmount > 0, viewModel.priorWeekVolumeAmount > 0 {
            return "This week and last week use different units."
        }
        if viewModel.weekShowsBodyweightReps {
            return "Logged reps."
        }
        return ProgressVolumeCopy.loggedVolumeDisclaimer
    }

    private func comparisonBar(
        title: String,
        valueLabel: String,
        fraction: Double,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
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
                        .frame(width: max(fraction > 0 ? 8 : 0, geo.size.width * min(1, max(0, fraction))))
                }
            }
            .frame(height: 10)
            .accessibilityLabel("\(title): \(valueLabel)")
        }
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
                        title: alert.exerciseName,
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
        let s = viewModel.weeklySummary
        return VStack(alignment: .leading, spacing: 16) {
            chartCard {
                LiftTrendBreakdown(
                    rising: s.trendingUp,
                    flat: s.trendingFlat,
                    dipping: s.trendingDown,
                    takeaway: viewModel.liftTrendTakeaway
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Open a lift")
                    .font(.headline)
                Text("Recent strength.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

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
                    Text("\(row.sessionCount) sessions · \(row.strengthCaption(unit: weightUnit.abbreviation))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    ProgressStatusBadge(status: row.status)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LiftSparkline(
                    values: row.sparkline,
                    accessibilityName: row.exercise.name,
                    scoresByReps: row.scoresByReps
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

/// Hero snapshot of this week's training. The labeled bars lower on the page compare the same span last week.
private struct ThisWeekHeroCard: View {
    var workoutCount: Int
    var volumeText: String?
    var unitAbbreviation: String
    var volumePercentChange: Double?
    var thisWeekVolume: Double
    var priorWeekVolume: Double
    var prCount: Int
    var supportingMessage: String?
    var accessibilitySummary: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var stacksMetrics: Bool {
        dynamicTypeSize.isAccessibilitySize
            || (horizontalSizeClass == .compact && dynamicTypeSize >= .xxxLarge)
    }

    private var metricSpacing: CGFloat {
        horizontalSizeClass == .regular ? 24 : 16
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerRow
            metrics
            if let supportingMessage {
                Text(supportingMessage)
                    .font(.subheadline)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let volumePercentChange, priorWeekVolume > 0, thisWeekVolume > 0 {
                deltaBlock(percent: volumePercentChange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("This week")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GymChartPalette.primary)
                .textCase(.uppercase)
            Spacer(minLength: 0)
            if prCount > 0 {
                Label(
                    prCount == 1 ? "1 PR" : "\(prCount) PRs",
                    systemImage: "trophy.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.statusGold)
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.statusGold.opacity(0.16), in: Capsule())
                .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var metrics: some View {
        let workoutMetric = metricBlock(
            value: "\(workoutCount)",
            caption: workoutCount == 1 ? "workout" : "workouts",
            valueFont: .largeTitle.weight(.bold)
        )

        if let volumeText {
            let volumeMetric = metricBlock(
                value: volumeText,
                caption: unitAbbreviation == "reps" ? "reps" : "\(unitAbbreviation) volume",
                valueFont: .title.weight(.semibold)
            )
            if stacksMetrics {
                VStack(alignment: .leading, spacing: metricSpacing) {
                    workoutMetric
                    volumeMetric
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: metricSpacing) {
                    workoutMetric
                    volumeMetric
                }
            }
        } else {
            workoutMetric
        }
    }

    private func metricBlock(value: String, caption: String, valueFont: Font) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(valueFont)
                .monospacedDigit()
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func deltaBlock(percent: Double) -> some View {
        let rounded = Int(abs(percent).rounded())
        let direction = deltaDirection(percent: percent, rounded: rounded)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: direction.symbol)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(direction.tint)
                    .frame(width: 28, height: 28)
                    .background(direction.tint.opacity(0.16), in: Circle())
                    .accessibilityHidden(true)
                Text(direction.percentLabel)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(direction.tint)
                Text("volume vs last week so far")
                    .font(.subheadline)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)

            volumeDeltaBar
        }
        .padding(12)
        .background(GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Track is the larger of the two weeks. A tick marks last week so an increase is still visible.
    private var volumeDeltaBar: some View {
        let ceiling = max(thisWeekVolume, priorWeekVolume, 1)
        let thisFraction = min(1, max(0, thisWeekVolume / ceiling))
        let priorFraction = min(1, max(0, priorWeekVolume / ceiling))
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(GymTheme.background.opacity(0.55))
                Capsule()
                    .fill(GymChartPalette.primary)
                    .frame(width: max(8, geo.size.width * thisFraction))
                Rectangle()
                    .fill(Color.textPrimary.opacity(0.85))
                    .frame(width: 2, height: 12)
                    .offset(x: max(0, geo.size.width * priorFraction - 1))
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }

    private func deltaDirection(percent: Double, rounded: Int) -> (symbol: String, tint: Color, percentLabel: String) {
        if rounded == 0 {
            return ("equal", Color.textSecondary, "0%")
        }
        if percent > 0 {
            return ("arrow.up", Color.brandAccentBright, "+\(rounded)%")
        }
        return ("arrow.down", Color.statusGold, "−\(rounded)%")
    }
}

#Preview("Progress") {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    return ProgressOverviewView()
        .modelContainer(container)
        .preferredColorScheme(.dark)
}

#Preview("This week hero") {
    ScrollView {
        VStack(spacing: 16) {
            ThisWeekHeroCard(
                workoutCount: 12,
                volumeText: "287,205",
                unitAbbreviation: "lbs",
                volumePercentChange: -25,
                thisWeekVolume: 287_205,
                priorWeekVolume: 382_940,
                prCount: 2,
                supportingMessage: nil,
                accessibilitySummary: "This week. 12 workouts. 287,205 lbs volume. Volume down 25 percent versus last week. 2 personal records."
            )
            ThisWeekHeroCard(
                workoutCount: 0,
                volumeText: nil,
                unitAbbreviation: "lbs",
                volumePercentChange: nil,
                thisWeekVolume: 0,
                priorWeekVolume: 0,
                prCount: 0,
                supportingMessage: "Log a workout to start this week's progress.",
                accessibilitySummary: "This week. 0 workouts. Log a workout to start this week's progress."
            )
            ThisWeekHeroCard(
                workoutCount: 3,
                volumeText: nil,
                unitAbbreviation: "lbs",
                volumePercentChange: nil,
                thisWeekVolume: 0,
                priorWeekVolume: 0,
                prCount: 0,
                supportingMessage: "Cardio is logged. Add strength sets to see volume.",
                accessibilitySummary: "This week. 3 workouts. Cardio is logged. Add strength sets to see volume."
            )
        }
        .padding(16)
    }
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}

#Preview("This week hero · iPad") {
    ThisWeekHeroCard(
        workoutCount: 12,
        volumeText: "287,205",
        unitAbbreviation: "lbs",
        volumePercentChange: -25,
        thisWeekVolume: 287_205,
        priorWeekVolume: 382_940,
        prCount: 2,
        supportingMessage: nil,
        accessibilitySummary: "This week. 12 workouts. 287,205 lbs volume. Volume down 25 percent versus last week. 2 personal records."
    )
    .padding(32)
    .frame(maxWidth: 880)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
    .environment(\.horizontalSizeClass, .regular)
}
