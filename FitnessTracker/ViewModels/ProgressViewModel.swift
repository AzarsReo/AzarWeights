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

    /// One-sentence story for the Progress landing (purpose before charts).
    var insightHeadline: String {
        let s = weeklySummary
        if s.workoutCount == 0 && liftRows.isEmpty {
            return hasCardioHistory
                ? "Cardio is logged — add strength sets to unlock lift trends."
                : "Log a workout to unlock your progress story."
        }
        var parts: [String] = []
        parts.append("\(s.workoutCount) workout\(s.workoutCount == 1 ? "" : "s") this week")
        if s.totalVolume > 0 {
            parts.append(String(format: "%.0f %@", s.totalVolume, displayUnit.abbreviation))
        }
        if s.prCount > 0 {
            parts.append("\(s.prCount) PR\(s.prCount == 1 ? "" : "s")")
        }
        if s.priorWeekVolume > 0, s.totalVolume > 0 {
            let delta = ((s.totalVolume - s.priorWeekVolume) / s.priorWeekVolume) * 100
            if abs(delta) >= 5 {
                parts.append(String(format: "%@%.0f%% volume vs last week", delta >= 0 ? "+" : "", delta))
            }
        }
        return parts.joined(separator: " · ")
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
