import Foundation
import SwiftData

/// Builds fake completed sessions from the active split so Progress charts have something to show.
enum SampleHistoryService {
    static let defaultCount = 100

    struct Result {
        var created: Int
        var message: String?
    }

    /// Spreads `count` completed workouts backward from today across the active split's days.
    @MainActor
    static func generate(
        count: Int = defaultCount,
        in context: ModelContext,
        weightUnit: WeightUnit = .lbs,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Result {
        guard count > 0 else {
            return Result(created: 0, message: "Nothing to generate.")
        }

        var activeDescriptor = FetchDescriptor<WorkoutSplit>(
            predicate: #Predicate { $0.isActive == true }
        )
        activeDescriptor.fetchLimit = 1
        guard let split = (try? context.fetch(activeDescriptor))?.first(where: { AccountScope.shows($0.ownerUID) }) else {
            return Result(created: 0, message: "Choose an active split first (Home or Workouts → Active Split).")
        }

        let templates = split.orderedTemplates.filter { !$0.orderedExercises.isEmpty }
        guard !templates.isEmpty else {
            return Result(created: 0, message: "The active split has no exercises to log.")
        }

        let schedule = buildSchedule(templates: templates, calendar: calendar)
        guard !schedule.isEmpty else {
            return Result(created: 0, message: "Assign weekdays to this split, then try again.")
        }

        var created = 0
        var day = calendar.startOfDay(for: now)
        // Start yesterday so Home's "today" card is not flooded with a fake completed session.
        day = calendar.date(byAdding: .day, value: -1, to: day) ?? day

        var safety = 0
        while created < count, safety < count * 14 {
            safety += 1
            let weekday = calendar.component(.weekday, from: day)
            if let template = schedule[weekday] ?? rotatingTemplate(templates, day: day, calendar: calendar) {
                insertSession(
                    template: template,
                    on: day,
                    sessionIndex: created,
                    context: context,
                    weightUnit: weightUnit,
                    calendar: calendar
                )
                created += 1
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }

        guard ModelSave.persist(context) else {
            context.rollback()
            return Result(created: 0, message: ModelSave.failureMessage)
        }
        WorkoutDataChange.notify()
        return Result(created: created, message: nil)
    }

    private static func buildSchedule(
        templates: [WorkoutTemplate],
        calendar: Calendar
    ) -> [Int: WorkoutTemplate] {
        var map: [Int: WorkoutTemplate] = [:]
        for template in templates {
            for weekday in template.assignedWeekdays where (1...7).contains(weekday) {
                if map[weekday] == nil {
                    map[weekday] = template
                }
            }
        }
        if !map.isEmpty { return map }

        // No weekdays set — rotate templates across Mon–Sat so sample history still lands.
        let preferred = [2, 3, 4, 5, 6, 7]
        for (index, template) in templates.enumerated() {
            map[preferred[index % preferred.count]] = template
        }
        return map
    }

    private static func rotatingTemplate(
        _ templates: [WorkoutTemplate],
        day: Date,
        calendar: Calendar
    ) -> WorkoutTemplate? {
        guard !templates.isEmpty else { return nil }
        let ordinal = calendar.ordinality(of: .day, in: .year, for: day) ?? 1
        return templates[(ordinal - 1) % templates.count]
    }

    private static func insertSession(
        template: WorkoutTemplate,
        on day: Date,
        sessionIndex: Int,
        context: ModelContext,
        weightUnit: WeightUnit,
        calendar: Calendar
    ) {
        let checkIn = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
        let durationMinutes = 45 + (sessionIndex % 40)
        let checkOut = checkIn.addingTimeInterval(TimeInterval(durationMinutes * 60))
        let session = WorkoutSession(
            checkedInAt: checkIn,
            checkedOutAt: checkOut,
            status: .completed,
            templateName: template.name,
            template: template
        )
        context.insert(session)

        // Older sessions first in time → lower sessionIndex is more recent (we walk backward).
        let progressStep = Double(sessionIndex)
        for templateExercise in template.orderedExercises {
            guard let exercise = templateExercise.exercise else { continue }
            let sessionExercise = SessionExercise(
                order: templateExercise.order,
                plannedSets: templateExercise.targetSets,
                plannedRepsMin: templateExercise.targetRepsMin,
                plannedRepsMax: templateExercise.targetRepsMax,
                session: session,
                exercise: exercise
            )
            context.insert(sessionExercise)

            if exercise.isCardio {
                let minutes = 12 + (sessionIndex % 20)
                let set = SetLog(
                    setNumber: 1,
                    weight: 0,
                    weightUnit: weightUnit.rawValue,
                    reps: 0,
                    durationSeconds: minutes * 60,
                    isWarmup: false,
                    completedAt: checkIn.addingTimeInterval(600),
                    sessionExercise: sessionExercise
                )
                context.insert(set)
                continue
            }

            let setCount = max(templateExercise.targetSets, 3)
            let base = baseWeight(for: exercise.name)
            // Mild upward trend for most lifts; every 4th lift goes flat to exercise plateau UI.
            let trending = !isPlateauLift(exercise.name)
            let gained = trending ? max(0, 24 - progressStep * 0.35) : 0
            let workingWeight = max(base * 0.55, (base + gained).rounded())

            for setNumber in 1...setCount {
                let repsTarget = max(
                    templateExercise.targetRepsMin,
                    min(templateExercise.targetRepsMax, templateExercise.targetRepsMin + (setNumber % 3))
                )
                let drop = Double(setNumber - 1) * 2.5
                let reps = max(1, repsTarget - (setNumber > setCount - 1 ? 1 : 0))
                let completedAt = checkIn.addingTimeInterval(TimeInterval(180 * setNumber))
                let set = SetLog(
                    setNumber: setNumber,
                    weight: max(5, workingWeight - drop),
                    weightUnit: weightUnit.rawValue,
                    reps: reps,
                    rpe: min(10, 6 + setNumber / 2),
                    isWarmup: false,
                    completedAt: completedAt,
                    sessionExercise: sessionExercise
                )
                context.insert(set)
            }
        }
    }

    private static func isPlateauLift(_ name: String) -> Bool {
        let key = name.lowercased()
        return key.contains("curl") || key.contains("calf") || key.contains("lateral")
    }

    private static func baseWeight(for name: String) -> Double {
        let key = name.lowercased()
        if key.contains("squat") { return 185 }
        if key.contains("deadlift") { return 225 }
        if key.contains("bench") { return 155 }
        if key.contains("row") { return 135 }
        if key.contains("press") || key.contains("overhead") { return 95 }
        if key.contains("rdl") || key.contains("romanian") { return 155 }
        if key.contains("leg press") { return 270 }
        if key.contains("pulldown") || key.contains("pull-up") || key.contains("pull up") { return 0 }
        if key.contains("curl") { return 45 }
        if key.contains("tricep") || key.contains("pushdown") { return 50 }
        if key.contains("raise") { return 20 }
        if key.contains("face pull") { return 40 }
        if key.contains("leg curl") || key.contains("leg extension") { return 90 }
        return 95
    }
}
