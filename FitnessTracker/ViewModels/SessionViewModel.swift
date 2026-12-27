import Foundation
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Owns an in-progress `WorkoutSession` (check-in, set logging, check-out).
@Observable
@MainActor
final class SessionViewModel {
    var session: WorkoutSession?
    var showSummary = false
    var summaryDuration: TimeInterval = 0
    var summaryVolume: Double = 0
    var summaryPRCount = 0
    /// True when the finished session can be saved as a new My Workout template.
    var shouldOfferSaveWorkout = false
    var workoutSaveCompleted = false
    var suggestedWorkoutName = "My Workout"
    /// Shown when a save or finish is refused. Nil after the user dismisses it.
    var saveError: String?

    private var startedFromCustomTemplate = false
    private var sessionStructureModified = false

    init(session: WorkoutSession? = nil) {
        self.session = session
    }

    /// Starts a workout, or resumes the one already in progress.
    /// Returns false when the new session could not be saved.
    @discardableResult
    func checkIn(
        template: WorkoutTemplate,
        context: ModelContext,
        weightUnit: WeightUnit = .lbs,
        now: Date = .now
    ) -> Bool {
        if let open = openSession(in: context) {
            resume(open)
            saveError = nil
            return true
        }
        saveError = nil

        let newSession = WorkoutSession(
            checkedInAt: now,
            status: .inProgress,
            templateName: template.name,
            template: template
        )
        context.insert(newSession)
        startedFromCustomTemplate = template.isCustom
        sessionStructureModified = false
        workoutSaveCompleted = false

        for templateExercise in template.orderedExercises {
            let sessionExercise = SessionExercise(
                order: templateExercise.order,
                plannedSets: templateExercise.targetSets,
                plannedRepsMin: templateExercise.targetRepsMin,
                plannedRepsMax: templateExercise.targetRepsMax,
                session: newSession,
                exercise: templateExercise.exercise
            )
            context.insert(sessionExercise)

            if let exercise = templateExercise.exercise {
                seedSets(
                    for: sessionExercise,
                    exercise: exercise,
                    context: context,
                    weightUnit: weightUnit
                )
            }
        }

        guard ModelSave.persist(context) else {
            context.delete(newSession)
            saveError = ModelSave.failureMessage
            return false
        }
        session = newSession
        showSummary = false
        return true
    }

    func resume(_ existing: WorkoutSession) {
        if existing.templateName.isEmpty {
            existing.templateName = existing.template?.name ?? ""
        }
        session = existing
        showSummary = false
        startedFromCustomTemplate = existing.template?.isCustom ?? false
        sessionStructureModified = false
        workoutSaveCompleted = false
    }

    /// Drops a session another screen already deleted, so later reads do not touch a dead model.
    func releaseIfDeleted() {
        guard let session, session.isDeleted else { return }
        self.session = nil
        showSummary = false
    }

    /// Finishes or removes in-progress sessions that have been open longer than the duration cap.
    func closeAbandonedSessions(in context: ModelContext, now: Date = .now) {
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.statusRaw == "inProgress" }
        )
        guard let open = try? context.fetch(descriptor).filter({ AccountScope.shows($0.ownerUID) }) else { return }
        var changed = false
        for item in open where now.timeIntervalSince(item.checkedInAt) > Self.maximumDuration {
            if item.hasLoggedWork {
                item.checkedOutAt = Self.checkoutDate(for: item, now: now)
                item.status = .completed
            } else {
                if session?.id == item.id {
                    session = nil
                }
                AccountSyncService.noteDeleted(session: item)
                context.delete(item)
            }
            changed = true
        }
        guard changed else { return }
        guard ModelSave.persist(context) else {
            context.rollback()
            saveError = ModelSave.failureMessage
            return
        }
        saveError = nil
        WorkoutDataChange.notify()
    }

    @discardableResult
    func checkOut(context: ModelContext, weightUnit: WeightUnit = .lbs, now: Date = .now) -> Bool {
        guard let session else { return false }
        guard session.hasLoggedWork else {
            saveError = "Log at least one set before finishing."
            return false
        }

        let end = Self.checkoutDate(for: session, now: now)
        session.checkedOutAt = end
        session.status = .completed

        summaryDuration = end.timeIntervalSince(session.checkedInAt)
        summaryVolume = session.totalVolume(in: weightUnit)
        summaryPRCount = countNewPRs(session: session, context: context, displayUnit: weightUnit)
        shouldOfferSaveWorkout = !startedFromCustomTemplate || sessionStructureModified
        if let sourceName = session.template?.name, !startedFromCustomTemplate {
            suggestedWorkoutName = "My \(sourceName)"
        } else {
            suggestedWorkoutName = session.template?.name ?? "My Workout"
        }

        guard ModelSave.persist(context) else {
            session.checkedOutAt = nil
            session.status = .inProgress
            saveError = ModelSave.failureMessage
            return false
        }
        saveError = nil
        WorkoutDataChange.notify()
        showSummary = true
        return true
    }

    /// A finished workout is never stored as longer than this, even if the phone was left checked in overnight.
    nonisolated static let maximumDuration: TimeInterval = 5 * 60 * 60

    nonisolated static func elapsed(since start: Date, now: Date) -> TimeInterval {
        max(0, min(now.timeIntervalSince(start), maximumDuration))
    }

    /// Ends the session at the last logged set, and never longer than five hours after check-in.
    nonisolated static func checkoutDate(for session: WorkoutSession, now: Date) -> Date {
        let latestLog = session.exercises
            .flatMap(\.sets)
            .compactMap(\.completedAt)
            .max()
        let naturalEnd = latestLog.map { min(max($0, session.checkedInAt), now) } ?? now
        let cap = session.checkedInAt.addingTimeInterval(maximumDuration)
        return min(naturalEnd, cap)
    }

    /// Saves the completed session structure as a new custom workout template.
    @discardableResult
    func saveSessionAsTemplate(name: String, context: ModelContext) -> Bool {
        guard let session else { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let template = WorkoutTemplate(
            name: trimmed,
            isCustom: true,
            isPreset: false,
            isStarterTemplate: false,
            split: nil
        )
        context.insert(template)

        for se in session.orderedExercises {
            guard let exercise = se.exercise else { continue }
            let targetSets: Int
            let repsMin: Int
            let repsMax: Int
            if exercise.isCardio {
                targetSets = 1
                repsMin = 0
                repsMax = 0
            } else {
                let straightSetCount = se.orderedSets.filter { !$0.isDropset }.count
                targetSets = max(straightSetCount, se.plannedSets, 1)
                repsMin = se.plannedRepsMin
                repsMax = se.plannedRepsMax
            }
            let row = TemplateExercise(
                order: se.order,
                targetSets: targetSets,
                targetRepsMin: repsMin,
                targetRepsMax: repsMax,
                template: template,
                exercise: exercise
            )
            context.insert(row)
        }

        guard ModelSave.persist(context) else {
            context.delete(template)
            saveError = ModelSave.failureMessage
            return false
        }
        saveError = nil
        workoutSaveCompleted = true
        return true
    }

    func addSet(to sessionExercise: SessionExercise, weightUnit: WeightUnit, context: ModelContext) {
        guard !sessionExercise.isCardio else { return }
        let nextNumber = (sessionExercise.orderedSets.last?.setNumber ?? 0) + 1
        // Carry the last straight-set weight. A dropset is lighter on purpose and should not seed the next working set.
        let lastStraight = sessionExercise.orderedSets.last { !$0.isDropset && !$0.isWarmup }
        let set = SetLog(
            setNumber: nextNumber,
            weight: lastStraight.map { $0.unit.convert($0.weight, to: weightUnit) } ?? 0,
            weightUnit: weightUnit.rawValue,
            reps: 0,
            rpe: nil,
            isWarmup: false,
            isDropset: false,
            completedAt: nil,
            sessionExercise: sessionExercise
        )
        context.insert(set)
        guard ModelSave.persist(context) else {
            context.delete(set)
            saveError = ModelSave.failureMessage
            return
        }
        saveError = nil
    }

    /// Inserts a dropset after the last logged straight set, or the last straight set if none are logged.
    /// Prefills a lower weight from that source set when it has one.
    func addDropset(to sessionExercise: SessionExercise, weightUnit: WeightUnit, context: ModelContext) {
        guard !sessionExercise.isCardio else { return }
        let ordered = sessionExercise.orderedSets
        let source = ordered.last { !$0.isDropset && !$0.isWarmup && $0.completedAt != nil }
            ?? ordered.last { !$0.isDropset && !$0.isWarmup }
        guard let source else { return }
        addDropset(after: source, to: sessionExercise, weightUnit: weightUnit, context: context, requireLogged: false)
    }

    /// Inserts a lighter drop immediately under `source`, after any drop already nested under that set.
    /// The source set must already be logged. A drop can itself take another drop.
    func addDropset(
        after source: SetLog,
        to sessionExercise: SessionExercise,
        weightUnit: WeightUnit,
        context: ModelContext
    ) {
        addDropset(after: source, to: sessionExercise, weightUnit: weightUnit, context: context, requireLogged: true)
    }

    private func addDropset(
        after source: SetLog,
        to sessionExercise: SessionExercise,
        weightUnit: WeightUnit,
        context: ModelContext,
        requireLogged: Bool
    ) {
        guard !sessionExercise.isCardio, !source.isWarmup else { return }
        if requireLogged, source.completedAt == nil { return }
        let ordered = sessionExercise.orderedSets
        guard let sourceIndex = ordered.firstIndex(where: { $0.id == source.id }) else { return }

        // Keep a later drop after any drop already attached to this set.
        var insertAfter = sourceIndex
        while insertAfter + 1 < ordered.count, ordered[insertAfter + 1].isDropset {
            insertAfter += 1
        }
        let insertNumber = ordered[insertAfter].setNumber + 1
        for item in ordered where item.setNumber >= insertNumber {
            item.setNumber += 1
        }

        let weightSource = ordered[insertAfter]
        let sourceWeight = weightSource.unit.convert(weightSource.weight, to: weightUnit)
        let dropped = sourceWeight > 0
            ? SetLog.suggestedDropWeight(from: sourceWeight, unit: weightUnit)
            : 0
        let set = SetLog(
            setNumber: insertNumber,
            weight: dropped,
            weightUnit: weightUnit.rawValue,
            reps: 0,
            rpe: nil,
            isWarmup: false,
            isDropset: true,
            completedAt: nil,
            sessionExercise: sessionExercise
        )
        set.applyDropset(true)
        context.insert(set)
        guard ModelSave.persist(context) else {
            context.rollback()
            saveError = ModelSave.failureMessage
            return
        }
        saveError = nil
    }

    /// Appends an exercise to today's session only (does not rewrite the split template).
    func addExercise(
        _ exercise: Exercise,
        context: ModelContext,
        weightUnit: WeightUnit
    ) {
        guard let session else { return }
        let nextOrder = (session.orderedExercises.last?.order ?? -1) + 1
        let sessionExercise = SessionExercise(
            order: nextOrder,
            plannedSets: exercise.isCardio ? 1 : 3,
            plannedRepsMin: 0,
            plannedRepsMax: 0,
            session: session,
            exercise: exercise
        )
        context.insert(sessionExercise)
        seedSets(
            for: sessionExercise,
            exercise: exercise,
            context: context,
            weightUnit: weightUnit
        )
        sessionStructureModified = true
        guard ModelSave.persist(context) else {
            context.rollback()
            saveError = ModelSave.failureMessage
            return
        }
        saveError = nil
    }

    /// Removes an exercise from today's session. Keeps at least one exercise.
    @discardableResult
    func removeExercise(_ sessionExercise: SessionExercise, context: ModelContext) -> Bool {
        guard let session else { return false }
        guard session.exercises.count > 1 else {
            saveError = "Keep at least one exercise in this workout."
            return false
        }
        AccountSyncService.noteDeleted("sessionExercises", id: sessionExercise.id)
        for set in sessionExercise.sets {
            AccountSyncService.noteDeleted("sets", id: set.id)
        }
        context.delete(sessionExercise)
        for (index, item) in session.orderedExercises.enumerated() {
            item.order = index
        }
        sessionStructureModified = true
        guard ModelSave.persist(context) else {
            context.rollback()
            saveError = ModelSave.failureMessage
            return false
        }
        saveError = nil
        return true
    }

    func removeSet(_ set: SetLog, from sessionExercise: SessionExercise, context: ModelContext) {
        guard sessionExercise.sets.count > 1 else { return }
        let removedID = set.id
        AccountSyncService.noteDeleted("sets", id: removedID)
        context.delete(set)
        let remaining = sessionExercise.orderedSets.filter { $0.id != removedID }
        for (index, item) in remaining.enumerated() {
            item.setNumber = index + 1
        }
        guard ModelSave.persist(context) else {
            context.rollback()
            saveError = ModelSave.failureMessage
            return
        }
        saveError = nil
    }

    /// Permanently removes the current session and all logged sets.
    @discardableResult
    func deleteSession(context: ModelContext) -> Bool {
        guard let session else { return false }
        AccountSyncService.noteDeleted(session: session)
        context.delete(session)
        guard ModelSave.persist(context) else {
            saveError = ModelSave.failureMessage
            return false
        }
        saveError = nil
        WorkoutDataChange.notify()
        self.session = nil
        showSummary = false
        return true
    }

    /// Replaces an exercise mid-session and re-seeds its sets from history or defaults.
    func swapExercise(
        _ sessionExercise: SessionExercise,
        to newExercise: Exercise,
        context: ModelContext,
        weightUnit: WeightUnit
    ) {
        guard sessionExercise.exercise?.id != newExercise.id else { return }

        for set in Array(sessionExercise.sets) {
            AccountSyncService.noteDeleted("sets", id: set.id)
            context.delete(set)
        }
        sessionExercise.exercise = newExercise

        if newExercise.isCardio {
            sessionExercise.plannedSets = 1
            sessionExercise.plannedRepsMin = 0
            sessionExercise.plannedRepsMax = 0
        }

        seedSets(
            for: sessionExercise,
            exercise: newExercise,
            context: context,
            weightUnit: weightUnit
        )
        sessionStructureModified = true
        guard ModelSave.persist(context) else {
            context.rollback()
            saveError = ModelSave.failureMessage
            return
        }
        saveError = nil
    }

    private func seedSets(
        for sessionExercise: SessionExercise,
        exercise: Exercise,
        context: ModelContext,
        weightUnit: WeightUnit
    ) {
        let previous = previousWorkingSets(for: exercise, context: context)
        let seedCount = exercise.isCardio ? 1 : max(sessionExercise.plannedSets, 1)
        for index in 0..<seedCount {
            let prior = previous.indices.contains(index) ? previous[index] : nil
            let set: SetLog
            if exercise.isCardio {
                set = SetLog(
                    setNumber: 1,
                    weight: 0,
                    weightUnit: weightUnit.rawValue,
                    reps: 0,
                    durationSeconds: nil,
                    isWarmup: false,
                    isDropset: false,
                    completedAt: nil,
                    sessionExercise: sessionExercise
                )
            } else {
                set = SetLog(
                    setNumber: index + 1,
                    weight: prior.map { $0.unit.convert($0.weight, to: weightUnit) } ?? 0,
                    weightUnit: weightUnit.rawValue,
                    // Leave reps blank — the user logs what they did; do not prefill a hard target.
                    reps: 0,
                    isWarmup: false,
                    isDropset: false,
                    completedAt: nil,
                    sessionExercise: sessionExercise
                )
            }
            context.insert(set)
        }
    }

    @discardableResult
    func markSetComplete(
        _ set: SetLog,
        for sessionExercise: SessionExercise,
        context: ModelContext,
        now: Date = .now
    ) -> Bool {
        guard set.isValidToLog(isCardio: sessionExercise.isCardio) else { return false }
        if set.isDropset {
            set.applyDropset(true)
        } else if set.isWarmup {
            set.applyWarmup(true)
        }
        set.completedAt = now
        guard ModelSave.persist(context) else {
            set.completedAt = nil
            saveError = ModelSave.failureMessage
            return false
        }
        saveError = nil
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
        return true
    }

    /// Ghost values from the most recent completed session for this exercise.
    func previousWorkingSets(for exercise: Exercise?, context: ModelContext) -> [SetLog] {
        guard let exercise else { return [] }
        let exerciseID = exercise.id
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.statusRaw == "completed" },
            sortBy: [SortDescriptor(\.checkedInAt, order: .reverse)]
        )
        guard let sessions = try? context.fetch(descriptor).filter({ AccountScope.shows($0.ownerUID) }) else { return [] }
        for session in sessions {
            if let match = session.orderedExercises.first(where: { $0.exercise?.id == exerciseID }) {
                let logged = match.loggedPeakSets
                if !logged.isEmpty { return logged }
            }
        }
        return []
    }

    func previousGhostText(for exercise: Exercise?, context: ModelContext, unit: WeightUnit) -> String? {
        let sets = previousWorkingSets(for: exercise, context: context)
        guard let exercise else { return nil }
        if exercise.isCardio {
            guard let last = sets.first(where: { $0.hasLoggedDuration }) else { return nil }
            return "Last: \(CardioFormat.minutesLabel(last.durationSeconds ?? 0))"
        }
        guard let best = SetLog.heaviest(sets, in: unit) else { return nil }
        let weight = best.unit.convert(best.weight, to: unit)
        return String(format: "Last: %.0f %@ × %d", weight, unit.abbreviation, best.reps)
    }

    private func countNewPRs(
        session: WorkoutSession,
        context: ModelContext,
        displayUnit: WeightUnit
    ) -> Int {
        var count = 0
        for se in session.orderedExercises {
            guard let exercise = se.exercise, !exercise.isCardio else { continue }
            guard !se.loggedPeakSets.isEmpty else { continue }
            let history = ProgressCalculator.completedSessionExercises(for: exercise, in: fetchCompleted(context: context))
                .filter { $0.session?.id != session.id }
            let priorMetrics = ProgressCalculator.metrics(for: history, displayUnit: displayUnit)
            let priorBest = priorMetrics.map(\.peakLoad).max() ?? 0
            let priorE1RM = priorMetrics.map(\.estimatedOneRepMax).max() ?? 0
            let currentPeak = ProgressCalculator.peakLoad(for: se, displayUnit: displayUnit)
            let currentE1RM = ProgressCalculator.bestEstimatedOneRepMax(for: se, displayUnit: displayUnit)
            let peakIsPR = (priorBest > 0 && currentPeak > priorBest) || (priorBest == 0 && currentPeak > 0)
            let estimatedMaxIsPR = priorE1RM > 0 && currentE1RM > priorE1RM
            if peakIsPR || estimatedMaxIsPR { count += 1 }
        }
        return count
    }

    private func openSession(in context: ModelContext) -> WorkoutSession? {
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.statusRaw == "inProgress" },
            sortBy: [SortDescriptor(\.checkedInAt, order: .reverse)]
        )
        return try? context.fetch(descriptor).first { AccountScope.shows($0.ownerUID) }
    }

    private func fetchCompleted(context: ModelContext) -> [WorkoutSession] {
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.statusRaw == "completed" }
        )
        return ((try? context.fetch(descriptor)) ?? []).filter { AccountScope.shows($0.ownerUID) }
    }
}
