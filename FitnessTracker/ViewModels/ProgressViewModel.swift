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
        /// Recent strength samples for sparklines (oldest → newest). e1RM, or best reps when load is 0.
        let sparkline: [Double]
        /// True when this lift is scored by reps because every logged peak set is 0 load.
        var scoresByReps: Bool = false

        func strengthCaption(unit: String) -> String {
            if scoresByReps {
                let reps = Int(lastE1RM.rounded())
                return reps == 1 ? "best 1 rep" : "best \(reps) reps"
            }
            return "e1RM \(String(format: "%.0f", lastE1RM)) \(unit)"
        }
    }

    struct WeeklySummary: Hashable {
        var totalVolume: Double = 0
        var priorWeekVolume: Double = 0
        var workoutCount: Int = 0
        var priorWeekWorkoutCount: Int = 0
        /// Reps from 0-load sets in the same span. Shown when the span has no weighted volume.
        var bodyweightReps: Int = 0
        var priorWeekBodyweightReps: Int = 0
        var prCount: Int = 0
        var trendingUp: Int = 0
        var trendingFlat: Int = 0
        var trendingDown: Int = 0
    }

    var selectedExercise: Exercise?
    var alerts: [PlateauDetectionService.Alert] = []
    var liftRows: [LiftRow] = []
    var muscleVolumes: [MuscleGroup: Double] = [:]
    var muscleBodyweightReps: [MuscleGroup: Int] = [:]
    var muscleStatuses: [MuscleGroup: ProgressStatus] = [:]
    var weeklySummary = WeeklySummary()
    var calendarDays: [TrainingCalendarHeatmap.DayCell] = []
    var displayUnit: WeightUnit = .lbs
    /// True when completed history is cardio only, so Progress can say so instead of "No workouts yet".
    var hasCardioHistory = false

    /// True when this week has bodyweight reps and no weighted volume, so Progress shows reps.
    var weekShowsBodyweightReps: Bool {
        weeklySummary.totalVolume <= 0 && weeklySummary.bodyweightReps > 0
    }

    var weekVolumeUnit: String {
        weekShowsBodyweightReps ? "reps" : displayUnit.abbreviation
    }

    var weekVolumeAmount: Double {
        weekShowsBodyweightReps ? Double(weeklySummary.bodyweightReps) : weeklySummary.totalVolume
    }

    /// Last week uses reps only when that span has bodyweight work and no weighted volume.
    var priorWeekShowsBodyweightReps: Bool {
        weeklySummary.priorWeekVolume <= 0 && weeklySummary.priorWeekBodyweightReps > 0
    }

    var priorWeekVolumeUnit: String {
        priorWeekShowsBodyweightReps ? "reps" : displayUnit.abbreviation
    }

    var priorWeekVolumeAmount: Double {
        priorWeekShowsBodyweightReps
            ? Double(weeklySummary.priorWeekBodyweightReps)
            : weeklySummary.priorWeekVolume
    }

    /// Percent comparison is valid only when both spans use the same unit.
    var weekUnitsMatch: Bool {
        weekVolumeUnit == priorWeekVolumeUnit
    }

    func muscleShowsReps(for group: MuscleGroup) -> Bool {
        (muscleVolumes[group] ?? 0) <= 0 && (muscleBodyweightReps[group] ?? 0) > 0
    }

    func muscleUnit(for group: MuscleGroup) -> String {
        muscleShowsReps(for: group) ? "reps" : displayUnit.abbreviation
    }

    func muscleDisplayVolume(for group: MuscleGroup) -> Double {
        if muscleShowsReps(for: group) {
            return Double(muscleBodyweightReps[group] ?? 0)
        }
        return muscleVolumes[group] ?? 0
    }

    var muscleBarRows: [MuscleVolumeBarChart.Row] {
        MuscleGroup.allCases.map { group in
            MuscleVolumeBarChart.Row(
                group: group,
                volume: muscleDisplayVolume(for: group),
                status: muscleStatuses[group] ?? .insufficientData,
                unit: muscleUnit(for: group)
            )
        }
    }

    /// Grouped volume for hero display, e.g. `287,205`. Does not change the stored number.
    func formattedVolume(_ volume: Double) -> String {
        Int(volume.rounded()).formatted(.number.grouping(.automatic))
    }

    var weekInsightShowsVolume: Bool { weekVolumeAmount > 0 }

    /// Percent change vs the same span last week when both spans have volume. Nil when a comparison is not possible.
    var weekInsightVolumePercentChange: Double? {
        let current = weekVolumeAmount
        let prior = priorWeekVolumeAmount
        guard weekUnitsMatch, current > 0, prior > 0 else { return nil }
        return ((current - prior) / prior) * 100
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
        if s.totalVolume <= 0 && s.bodyweightReps <= 0 {
            return hasCardioHistory
                ? "Cardio is logged. Add strength sets to see volume."
                : "Add weighted sets to see volume."
        }
        return nil
    }

    /// One-line takeaway under the this-week-so-far vs last-week-so-far volume bars.
    var volumeComparisonTakeaway: String {
        let unit = weekVolumeUnit
        let current = weekVolumeAmount
        let prior = priorWeekVolumeAmount
        if current <= 0 && prior <= 0 {
            return "No volume logged."
        }
        if !weekUnitsMatch, current > 0, prior > 0 {
            return "\(formattedVolume(current)) \(unit) this week so far. Last week so far: \(formattedVolume(prior)) \(priorWeekVolumeUnit)."
        }
        if prior <= 0 {
            return "\(formattedVolume(current)) \(unit) this week so far."
        }
        if current <= 0 {
            return "No volume this week so far."
        }
        let delta = ((current - prior) / prior) * 100
        let rounded = Int(abs(delta).rounded())
        if rounded == 0 {
            return "Unchanged vs last week so far."
        }
        let direction = delta > 0 ? "Up" : "Down"
        return "\(direction) \(rounded)% vs last week so far."
    }

    /// One-line takeaway under the training calendar.
    var consistencyTakeaway: String {
        let trained = calendarDays.filter { $0.workoutCount > 0 }.count
        let dayWord = trained == 1 ? "day" : "days"
        return "\(trained) \(dayWord) trained."
    }

    /// One-line takeaway under the muscle volume bars.
    var muscleVolumeTakeaway: String {
        let weighted = muscleBarRows.filter { $0.unit != "reps" && $0.volume > 0 }
        if let top = weighted.max(by: { $0.volume < $1.volume }) {
            return "\(top.group.rawValue), \(formattedVolume(top.volume)) \(displayUnit.abbreviation)."
        }
        guard let top = muscleBarRows
            .filter({ $0.volume > 0 })
            .max(by: { $0.volume < $1.volume })
        else {
            return "No muscle volume logged this week."
        }
        return "\(top.group.rawValue), \(formattedVolume(top.volume)) reps."
    }

    /// One-line takeaway above the lift list.
    var liftTrendTakeaway: String {
        let s = weeklySummary
        let tracked = s.trendingUp + s.trendingFlat + s.trendingDown
        guard tracked > 0 else {
            return "Trends appear after a few sessions."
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
            parts.append(
                weekVolumeUnit == "reps"
                    ? "\(formattedVolume(weekVolumeAmount)) reps"
                    : "\(formattedVolume(weekVolumeAmount)) \(weekVolumeUnit) volume"
            )
        }

        if let delta = weekInsightVolumePercentChange {
            let rounded = Int(abs(delta).rounded())
            if rounded == 0 {
                parts.append("Volume unchanged versus last week so far")
            } else if delta > 0 {
                parts.append("Volume up \(rounded) percent versus last week so far")
            } else {
                parts.append("Volume down \(rounded) percent versus last week so far")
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
            let repScoring = ProgressCalculator.usesRepScoring(metrics)
            let spark = Array(metrics.suffix(8).map { ProgressCalculator.strengthValue($0, repScoring: repScoring) })
            let lastStrength = metrics.last.map { ProgressCalculator.strengthValue($0, repScoring: repScoring) } ?? 0
            return LiftRow(
                id: exercise.id,
                exercise: exercise,
                status: status,
                lastE1RM: lastStrength,
                sessionCount: metrics.count,
                sparkline: spark,
                scoresByReps: repScoring
            )
        }
        .sorted { $0.exercise.name < $1.exercise.name }

        let weekStart = ProgressCalculator.weekBounds().start
        var volumes: [MuscleGroup: Double] = [:]
        var bodyweightReps: [MuscleGroup: Int] = [:]
        var statuses: [MuscleGroup: ProgressStatus] = [:]
        let muscleWeekEnd = Date.now.addingTimeInterval(1)
        for group in MuscleGroup.allCases {
            let volume = ProgressCalculator.muscleGroupVolume(
                group: group,
                sessions: completed,
                displayUnit: displayUnit,
                since: weekStart
            )
            volumes[group] = volume
            bodyweightReps[group] = ProgressCalculator.unloadedReps(
                sessions: completed,
                start: weekStart,
                end: muscleWeekEnd,
                displayUnit: displayUnit,
                muscleGroup: group
            )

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
        muscleBodyweightReps = bodyweightReps
        muscleStatuses = statuses

        let span = ProgressCalculator.sameSpanWeekWindows()
        let bounds = ProgressCalculator.weekBounds()
        let weekSessions = completed.filter {
            $0.checkedInAt >= span.start && $0.checkedInAt < span.end
        }
        let priorSessions = completed.filter {
            $0.checkedInAt >= span.priorStart && $0.checkedInAt < span.priorEnd
        }

        var summary = WeeklySummary()
        summary.totalVolume = ProgressCalculator.volumeInRange(
            sessions: completed,
            start: span.start,
            end: span.end,
            displayUnit: displayUnit
        )
        summary.priorWeekVolume = ProgressCalculator.volumeInRange(
            sessions: completed,
            start: span.priorStart,
            end: span.priorEnd,
            displayUnit: displayUnit
        )
        summary.bodyweightReps = ProgressCalculator.unloadedReps(
            sessions: completed,
            start: span.start,
            end: span.end,
            displayUnit: displayUnit
        )
        summary.priorWeekBodyweightReps = ProgressCalculator.unloadedReps(
            sessions: completed,
            start: span.priorStart,
            end: span.priorEnd,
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
            if ProgressCalculator.usesRepScoring(metrics) {
                let priorBest = metrics.dropLast().map(\.bestReps).max() ?? 0
                if latest.bestReps > priorBest {
                    summary.prCount += 1
                }
            } else {
                let priorBest = metrics.dropLast().map(\.peakLoad).max() ?? 0
                if latest.peakLoad > priorBest {
                    summary.prCount += 1
                }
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
