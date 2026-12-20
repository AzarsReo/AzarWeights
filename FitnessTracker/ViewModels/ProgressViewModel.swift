import Foundation
import SwiftData
import SwiftUI

/// Feeds the Progress tab: per-lift metrics, muscle volume, calendar rhythm, and plateau alerts.
@Observable
@MainActor
final class ProgressViewModel {
    struct LiftRow: Identifiable, Hashable {
        let id: UUID
        let exercise: Exercise
        let status: ProgressStatus
        let lastE1RM: Double
        let sessionCount: Int
        /// Recent e1RM samples for sparklines (oldest → newest).
        let sparkline: [Double]
    }

    struct WeeklySummary: Hashable {
        var totalVolume: Double = 0
        var priorWeekVolume: Double = 0
        var workoutCount: Int = 0
        var priorWeekWorkoutCount: Int = 0
        var prCount: Int = 0
        var trendingUp: Int = 0
        var trendingFlat: Int = 0
        var trendingDown: Int = 0
    }

    var selectedExercise: Exercise?
    var alerts: [PlateauDetectionService.Alert] = []
    var liftRows: [LiftRow] = []
    var muscleVolumes: [MuscleGroup: Double] = [:]
    var muscleStatuses: [MuscleGroup: ProgressStatus] = [:]
    var weeklySummary = WeeklySummary()
    var calendarDays: [TrainingCalendarHeatmap.DayCell] = []
    var displayUnit: WeightUnit = .lbs
    /// True when completed history is cardio only, so Progress can say so instead of "No workouts yet".
    var hasCardioHistory = false

    var muscleBarRows: [MuscleVolumeBarChart.Row] {
        MuscleGroup.allCases.map { group in
            MuscleVolumeBarChart.Row(
                group: group,
                volume: muscleVolumes[group] ?? 0,
                status: muscleStatuses[group] ?? .insufficientData
            )
        }
    }

    /// Grouped volume for hero display, e.g. `287,205`. Does not change the stored number.
    func formattedVolume(_ volume: Double) -> String {
        Int(volume.rounded()).formatted(.number.grouping(.automatic))
    }

    var weekInsightShowsVolume: Bool { weeklySummary.totalVolume > 0 }

    /// Percent change vs last week when both weeks have volume. Nil when a comparison is not possible.
    var weekInsightVolumePercentChange: Double? {
        let s = weeklySummary
        guard s.totalVolume > 0, s.priorWeekVolume > 0 else { return nil }
        return ((s.totalVolume - s.priorWeekVolume) / s.priorWeekVolume) * 100
    }

    /// Copy for empty or low-data weeks so the hero card still reads as intentional.
    var weekInsightSupportingMessage: String? {
        let s = weeklySummary
        if s.workoutCount == 0 && liftRows.isEmpty {
            return hasCardioHistory
                ? "Cardio is logged. Add strength sets to unlock volume and lift trends."
                : "Log a workout to start this week's progress."
        }
        if s.workoutCount == 0 {
            return "No workouts logged this week yet."
        }
        if s.totalVolume <= 0 {
            return hasCardioHistory
                ? "Cardio is logged. Add strength sets to see volume."
                : "Add weighted sets to see volume."
        }
        return nil
    }

    /// One-line takeaway under the this-week vs last-week volume bars.
    var volumeComparisonTakeaway: String {
        let s = weeklySummary
        let unit = displayUnit.abbreviation
        if s.totalVolume <= 0 && s.priorWeekVolume <= 0 {
            return "No logged volume this week or last week."
        }
        if s.priorWeekVolume <= 0 {
            return "\(formattedVolume(s.totalVolume)) \(unit) logged this week. Last week had no volume to compare."
        }
        if s.totalVolume <= 0 {
            return "No volume logged this week. Last week was \(formattedVolume(s.priorWeekVolume)) \(unit)."
        }
        let delta = ((s.totalVolume - s.priorWeekVolume) / s.priorWeekVolume) * 100
        let rounded = Int(abs(delta).rounded())
        let thisWeek = "\(formattedVolume(s.totalVolume)) \(unit)"
        let lastWeek = "\(formattedVolume(s.priorWeekVolume)) \(unit)"
        if rounded == 0 {
            return "Volume is unchanged versus last week at \(thisWeek)."
        }
        let direction = delta > 0 ? "up" : "down"
        return "This week’s volume is \(direction) \(rounded)% versus last week (\(thisWeek) vs \(lastWeek))."
    }

    /// One-line takeaway under the training calendar.
    var consistencyTakeaway: String {
        let trained = calendarDays.filter { $0.workoutCount > 0 }.count
        let s = weeklySummary
        let workoutWord = s.workoutCount == 1 ? "workout" : "workouts"
        let priorWord = s.priorWeekWorkoutCount == 1 ? "workout" : "workouts"
        return "\(trained) days trained this month. \(s.workoutCount) \(workoutWord) this week vs \(s.priorWeekWorkoutCount) \(priorWord) last week."
    }

    /// One-line takeaway under the muscle volume bars.
    var muscleVolumeTakeaway: String {
        let unit = displayUnit.abbreviation
        guard let top = muscleBarRows
            .filter({ $0.volume > 0 })
            .max(by: { $0.volume < $1.volume })
        else {
            return "No muscle volume logged this week."
        }
        return "Highest this week: \(top.group.rawValue) at \(formattedVolume(top.volume)) \(unit)."
    }

    /// One-line takeaway above the lift list.
    var liftTrendTakeaway: String {
        let s = weeklySummary
        let tracked = s.trendingUp + s.trendingFlat + s.trendingDown
        guard tracked > 0 else {
            return "Lift trends appear after a few logged sessions."
        }
        return "\(s.trendingUp) rising, \(s.trendingFlat) flat, \(s.trendingDown) dipping."
    }

    /// VoiceOver summary: workouts, volume, and week-over-week delta when those values exist.
    var weekInsightAccessibilityLabel: String {
        let s = weeklySummary
        var parts: [String] = ["This week"]
        let workoutWord = s.workoutCount == 1 ? "workout" : "workouts"
        parts.append("\(s.workoutCount) \(workoutWord)")

        if let message = weekInsightSupportingMessage, s.totalVolume <= 0 {
            parts.append(message)
        }

        if weekInsightShowsVolume {
            parts.append("\(formattedVolume(s.totalVolume)) \(displayUnit.abbreviation) volume")
        }

        if let delta = weekInsightVolumePercentChange {
            let rounded = Int(abs(delta).rounded())
            if rounded == 0 {
                parts.append("Volume unchanged versus last week")
            } else if delta > 0 {
                parts.append("Volume up \(rounded) percent versus last week")
            } else {
                parts.append("Volume down \(rounded) percent versus last week")
            }
        }

        if s.prCount > 0 {
            let prWord = s.prCount == 1 ? "personal record" : "personal records"
            parts.append("\(s.prCount) \(prWord)")
        }

        return parts.joined(separator: ". ") + "."
    }

    func refresh(context: ModelContext, displayUnit: WeightUnit = .lbs) {
        self.displayUnit = displayUnit

        let sessionDescriptor = FetchDescriptor<WorkoutSession>(
            sortBy: [SortDescriptor(\.checkedInAt, order: .reverse)]
        )
        let sessions = (try? context.fetch(sessionDescriptor)) ?? []
        let completed = sessions.filter { $0.status == .completed }

        let exerciseDescriptor = FetchDescriptor<Exercise>(
            sortBy: [SortDescriptor(\.name)]
        )
        let exercises = (try? context.fetch(exerciseDescriptor)) ?? []

        let trainedIDs = Set(
            completed.flatMap(\.exercises).compactMap { $0.exercise?.id }
        )
        let trained = exercises.filter { trainedIDs.contains($0.id) && !$0.isCardio }
        hasCardioHistory = completed.contains { session in
            session.exercises.contains { $0.isCardio && !$0.loggedWorkingSets.isEmpty }
        }

        alerts = PlateauDetectionService.alerts(
            exercises: trained,
            sessions: completed,
            displayUnit: displayUnit
        )

        liftRows = trained.map { exercise in
            let ses = ProgressCalculator.completedSessionExercises(for: exercise, in: completed)
            let metrics = ProgressCalculator.metrics(for: ses, displayUnit: displayUnit)
            let status = PlateauDetectionService.status(from: metrics)
            let spark = Array(metrics.suffix(8).map(\.estimatedOneRepMax))
            return LiftRow(
                id: exercise.id,
                exercise: exercise,
                status: status,
                lastE1RM: metrics.last?.estimatedOneRepMax ?? 0,
                sessionCount: metrics.count,
                sparkline: spark
            )
        }
        .sorted { $0.exercise.name < $1.exercise.name }

        let weekStart = ProgressCalculator.weekBounds().start
        var volumes: [MuscleGroup: Double] = [:]
        var statuses: [MuscleGroup: ProgressStatus] = [:]
        for group in MuscleGroup.allCases {
            let volume = ProgressCalculator.muscleGroupVolume(
                group: group,
                sessions: completed,
                displayUnit: displayUnit,
                since: weekStart
            )
            volumes[group] = volume

            let groupLifts = liftRows.filter { $0.exercise.muscleGroupEnum == group }
            if groupLifts.isEmpty {
                statuses[group] = .insufficientData
            } else if groupLifts.contains(where: { $0.status == .takingADip }) {
                statuses[group] = .takingADip
            } else if groupLifts.filter({ $0.status == .confirmedPlateau || $0.status == .plateauing }).count >= 2 {
                statuses[group] = .plateauing
            } else if groupLifts.contains(where: { $0.status == .gettingStronger }) {
                statuses[group] = .gettingStronger
            } else if groupLifts.contains(where: { $0.status == .buildingCapacity }) {
                statuses[group] = .buildingCapacity
            } else {
                statuses[group] = groupLifts.first?.status ?? .insufficientData
            }
        }
        muscleVolumes = volumes
        muscleStatuses = statuses

        let bounds = ProgressCalculator.weekBounds()
        let priorStart = Calendar.current.date(byAdding: .day, value: -7, to: bounds.start) ?? bounds.start
        let weekSessions = completed.filter {
            $0.checkedInAt >= bounds.start && $0.checkedInAt < bounds.end
        }
        let priorSessions = completed.filter {
            $0.checkedInAt >= priorStart && $0.checkedInAt < bounds.start
        }

        var summary = WeeklySummary()
        summary.totalVolume = ProgressCalculator.volumeInRange(
            sessions: completed,
            start: bounds.start,
            end: bounds.end,
            displayUnit: displayUnit
        )
        summary.priorWeekVolume = ProgressCalculator.volumeInRange(
            sessions: completed,
            start: priorStart,
            end: bounds.start,
            displayUnit: displayUnit
        )
        summary.workoutCount = weekSessions.count
        summary.priorWeekWorkoutCount = priorSessions.count
        summary.trendingUp = liftRows.filter { $0.status == .gettingStronger || $0.status == .buildingCapacity }.count
        summary.trendingFlat = liftRows.filter { $0.status == .plateauing || $0.status == .confirmedPlateau }.count
        summary.trendingDown = liftRows.filter { $0.status == .takingADip }.count

        for row in liftRows {
            let ses = ProgressCalculator.completedSessionExercises(for: row.exercise, in: completed)
            let metrics = ProgressCalculator.metrics(for: ses, displayUnit: displayUnit)
            guard let latest = metrics.last, latest.date >= bounds.start else { continue }
            let priorBest = metrics.dropLast().map(\.peakLoad).max() ?? 0
            if latest.peakLoad > priorBest {
                summary.prCount += 1
            }
        }
        weeklySummary = summary
        calendarDays = buildCalendarDays(completed: completed, displayUnit: displayUnit)
    }

    func lifts(for group: MuscleGroup) -> [LiftRow] {
        liftRows.filter { $0.exercise.muscleGroupEnum == group }
    }

    /// Current calendar month (rest vs trained).
    private func buildCalendarDays(
        completed: [WorkoutSession],
        displayUnit: WeightUnit
    ) -> [TrainingCalendarHeatmap.DayCell] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: today)),
              let dayCount = calendar.range(of: .day, in: .month, for: today)?.count
        else { return [] }

        var countByDay: [Date: Int] = [:]
        var volumeByDay: [Date: Double] = [:]
        for session in completed {
            let day = calendar.startOfDay(for: session.checkedInAt)
            guard day >= start else { continue }
            countByDay[day, default: 0] += 1
            volumeByDay[day, default: 0] += ProgressCalculator.sessionVolume(session, in: displayUnit)
        }

        return (0..<dayCount).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            return TrainingCalendarHeatmap.DayCell(
                date: date,
                workoutCount: countByDay[date] ?? 0,
                volume: volumeByDay[date] ?? 0
            )
        }
    }
}
