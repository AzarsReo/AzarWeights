import SwiftData
import XCTest
@testable import FitnessTracker

final class FitnessTrackerTests: XCTestCase {
    func testDefaultWeightUnitIsPounds() {
        XCTAssertEqual(WeightUnit.lbs.rawValue, "lbs")
        XCTAssertEqual(WeightUnit.kg.rawValue, "kg")
    }

    func testEpleyFormula() {
        let e1rm = ProgressCalculator.estimatedOneRepMax(weight: 200, reps: 5)
        XCTAssertEqual(e1rm, 200 * (1 + 5.0 / 30.0), accuracy: 0.0001)
    }

    func testSettingsKeys() {
        XCTAssertEqual(SettingsKeys.weightUnit, "settings.weightUnit")
        XCTAssertEqual(SettingsKeys.hasSeededPresetData, "settings.hasSeededPresetData")
    }

    func testLoggedSetRequiresExplicitCompletion() {
        let set = SetLog(setNumber: 1, weight: 135, reps: 8, completedAt: nil)
        XCTAssertFalse(set.countsTowardStrengthAnalytics)
        set.completedAt = .now
        XCTAssertTrue(set.countsTowardStrengthAnalytics)
    }

    func testSetRegressionOnlyAgainstPriorSessionGhost() {
        let priorInSession = SetLog(setNumber: 1, weight: 100, reps: 10, completedAt: .now)
        // Same-day drop vs set 1 must not flag — normal fatigue / straight sets.
        let setTwo = SetLog(setNumber: 2, weight: 95, reps: 10, completedAt: .now)
        XCTAssertFalse(setTwo.isRegression(previousInSession: priorInSession, ghostSet: nil, displayUnit: .lbs))

        let ghost = SetLog(setNumber: 1, weight: 120, reps: 5, completedAt: .now)
        let lighterThanLast = SetLog(setNumber: 1, weight: 115, reps: 5, completedAt: .now)
        XCTAssertTrue(lighterThanLast.isRegression(previousInSession: nil, ghostSet: ghost, displayUnit: .lbs))
        XCTAssertFalse(SetLog(setNumber: 1, weight: 120, reps: 4, completedAt: .now)
            .isRegression(previousInSession: nil, ghostSet: ghost, displayUnit: .lbs))
    }

    func testSessionVolumeConvertsMixedUnits() {
        let session = WorkoutSession(status: .completed)
        let exercise = SessionExercise(order: 0, session: session)
        let lbsSet = SetLog(setNumber: 1, weight: 100, weightUnit: WeightUnit.lbs.rawValue, reps: 10, completedAt: .now, sessionExercise: exercise)
        let kgSet = SetLog(setNumber: 2, weight: 100, weightUnit: WeightUnit.kg.rawValue, reps: 5, completedAt: .now, sessionExercise: exercise)
        exercise.sets = [lbsSet, kgSet]
        session.exercises = [exercise]

        let totalLbs = ProgressCalculator.sessionVolume(session, in: .lbs)
        let expectedKgAsLbs = WeightUnit.kg.convert(100, to: .lbs) * 5
        XCTAssertEqual(totalLbs, 100 * 10 + expectedKgAsLbs, accuracy: 0.01)
    }


    func testCheckoutDateCapsAtFiveHoursAndLastLog() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let session = WorkoutSession(checkedInAt: start, status: .inProgress)
        let se = SessionExercise(order: 0, session: session)
        let loggedAt = start.addingTimeInterval(40 * 60)
        let set = SetLog(setNumber: 1, weight: 135, reps: 8, completedAt: loggedAt, sessionExercise: se)
        se.sets = [set]
        session.exercises = [se]

        let nextDay = start.addingTimeInterval(21 * 60 * 60)
        let end = SessionViewModel.checkoutDate(for: session, now: nextDay)
        XCTAssertEqual(end, loggedAt)
        XCTAssertEqual(SessionViewModel.elapsed(since: start, now: nextDay), SessionViewModel.maximumDuration)
    }

    func testHeaviestSetComparesAfterUnitConversion() {
        let lightLbs = SetLog(setNumber: 1, weight: 200, weightUnit: WeightUnit.lbs.rawValue, reps: 5)
        let heavyKg = SetLog(setNumber: 2, weight: 100, weightUnit: WeightUnit.kg.rawValue, reps: 5)
        let best = SetLog.heaviest([lightLbs, heavyKg], in: .lbs)
        XCTAssertEqual(best?.id, heavyKg.id)
    }

    func testTrainingStreakSkipsUnassignedRestDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        // Wednesday, Jan 3, 2024
        let wednesday = calendar.date(from: DateComponents(year: 2024, month: 1, day: 3))!
        let monday = calendar.date(byAdding: .day, value: -2, to: wednesday)!
        let completed = Set([
            calendar.startOfDay(for: monday),
            calendar.startOfDay(for: wednesday)
        ])
        let streak = TrainingStreak.count(
            completedDays: completed,
            assignedWeekdays: [2, 4],
            today: wednesday,
            calendar: calendar
        )
        XCTAssertEqual(streak.count, 2)
        XCTAssertEqual(streak.unit, "days")
    }

    func testSessionKeepsTemplateNameWhenTemplateLinkIsGone() {
        let session = WorkoutSession(templateName: "Push A")
        XCTAssertEqual(session.displayName, "Push A")
    }

    func testDropsetCountsTowardVolumeButNotPeakOrRegression() {
        let session = WorkoutSession(status: .completed)
        let exercise = SessionExercise(order: 0, session: session)
        let working = SetLog(setNumber: 1, weight: 185, reps: 8, completedAt: .now, sessionExercise: exercise)
        let drop = SetLog(
            setNumber: 2,
            weight: 145,
            reps: 12,
            isDropset: true,
            completedAt: .now,
            sessionExercise: exercise
        )
        exercise.sets = [working, drop]
        session.exercises = [exercise]

        XCTAssertTrue(drop.countsTowardStrengthAnalytics)
        XCTAssertFalse(drop.countsTowardPeakAndEstimatedMax)
        XCTAssertFalse(drop.isWarmup)
        XCTAssertEqual(ProgressCalculator.sessionExerciseVolume(exercise, in: .lbs), 185 * 8 + 145 * 12, accuracy: 0.01)
        XCTAssertEqual(ProgressCalculator.peakLoad(for: exercise, displayUnit: .lbs), 185, accuracy: 0.01)
        XCTAssertEqual(
            ProgressCalculator.bestEstimatedOneRepMax(for: exercise, displayUnit: .lbs),
            ProgressCalculator.estimatedOneRepMax(weight: 185, reps: 8),
            accuracy: 0.01
        )

        let ghost = SetLog(setNumber: 2, weight: 185, reps: 8, completedAt: .now)
        XCTAssertFalse(drop.isRegression(previousInSession: nil, ghostSet: ghost, displayUnit: .lbs))
        XCTAssertEqual(SetLog(setNumber: 3, weight: 100, reps: 8, isWarmup: true, isDropset: true).isDropset, false)
    }

    func testSuggestedDropWeightIsLighterAndEditableStep() {
        XCTAssertEqual(SetLog.suggestedDropWeight(from: 185, unit: .lbs), 150, accuracy: 0.01)
        XCTAssertEqual(SetLog.suggestedDropWeight(from: 80, unit: .kg), 65, accuracy: 0.01)
        XCTAssertLessThan(SetLog.suggestedDropWeight(from: 10, unit: .lbs), 10)
        XCTAssertEqual(SetLog.suggestedDropWeight(from: 0, unit: .lbs), 0, accuracy: 0.01)
    }

    func testDropsetPropertyDefaultsOffForExistingSets() {
        let set = SetLog(setNumber: 1, weight: 135, reps: 8, completedAt: nil)
        XCTAssertFalse(set.isDropset)
    }

    @MainActor
    func testAddDropsetInsertsAfterLastLoggedStraightSet() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let exercise = Exercise(
            name: "Bench Press",
            muscleGroup: MuscleGroup.chest.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.push.rawValue
        )
        let session = WorkoutSession(status: .inProgress)
        let sessionExercise = SessionExercise(order: 0, plannedSets: 3, session: session, exercise: exercise)
        let set1 = SetLog(setNumber: 1, weight: 185, reps: 8, completedAt: .now, sessionExercise: sessionExercise)
        let set2 = SetLog(setNumber: 2, weight: 185, reps: 0, completedAt: nil, sessionExercise: sessionExercise)
        let set3 = SetLog(setNumber: 3, weight: 135, reps: 0, completedAt: nil, sessionExercise: sessionExercise)
        sessionExercise.sets = [set1, set2, set3]
        session.exercises = [sessionExercise]
        context.insert(exercise)
        context.insert(session)
        try context.save()

        let viewModel = SessionViewModel(session: session)
        viewModel.addDropset(to: sessionExercise, weightUnit: .lbs, context: context)

        let ordered = sessionExercise.orderedSets
        XCTAssertEqual(ordered.map(\.setNumber), [1, 2, 3, 4])
        XCTAssertEqual(ordered[0].id, set1.id)
        XCTAssertTrue(ordered[1].isDropset)
        XCTAssertEqual(ordered[1].weight, SetLog.suggestedDropWeight(from: 185, unit: .lbs), accuracy: 0.01)
        XCTAssertEqual(ordered[2].id, set2.id)
        XCTAssertEqual(ordered[3].id, set3.id)
        XCTAssertEqual(ordered[3].weight, 135, accuracy: 0.01)
    }

    @MainActor
    func testAddDropsetAfterLoggedSetNestsUnderThatSet() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let exercise = Exercise(
            name: "Bench Press",
            muscleGroup: MuscleGroup.chest.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.push.rawValue
        )
        let session = WorkoutSession(status: .inProgress)
        let sessionExercise = SessionExercise(order: 0, plannedSets: 3, session: session, exercise: exercise)
        let set1 = SetLog(setNumber: 1, weight: 185, reps: 8, completedAt: .now, sessionExercise: sessionExercise)
        let set2 = SetLog(setNumber: 2, weight: 185, reps: 0, completedAt: nil, sessionExercise: sessionExercise)
        sessionExercise.sets = [set1, set2]
        session.exercises = [sessionExercise]
        context.insert(exercise)
        context.insert(session)
        try context.save()

        let viewModel = SessionViewModel(session: session)
        viewModel.addDropset(after: set2, to: sessionExercise, weightUnit: .lbs, context: context)
        XCTAssertEqual(sessionExercise.orderedSets.count, 2)

        viewModel.addDropset(after: set1, to: sessionExercise, weightUnit: .lbs, context: context)
        let ordered = sessionExercise.orderedSets
        XCTAssertEqual(ordered.map(\.setNumber), [1, 2, 3])
        XCTAssertTrue(ordered[1].isDropset)
        XCTAssertEqual(ordered[2].id, set2.id)
    }

    @MainActor
    func testPreviousWorkingSetsSkipDropsetsAndKeepStraightOrder() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let exercise = Exercise(
            name: "Bench Press",
            muscleGroup: MuscleGroup.chest.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.push.rawValue
        )
        let session = WorkoutSession(status: .completed)
        let sessionExercise = SessionExercise(order: 0, session: session, exercise: exercise)
        let set1 = SetLog(setNumber: 1, weight: 185, reps: 8, completedAt: .now, sessionExercise: sessionExercise)
        let drop = SetLog(
            setNumber: 2,
            weight: 150,
            reps: 12,
            isDropset: true,
            completedAt: .now,
            sessionExercise: sessionExercise
        )
        let set3 = SetLog(setNumber: 3, weight: 175, reps: 8, completedAt: .now, sessionExercise: sessionExercise)
        sessionExercise.sets = [set1, drop, set3]
        session.exercises = [sessionExercise]
        context.insert(exercise)
        context.insert(session)
        try context.save()

        let ghosts = SessionViewModel().previousWorkingSets(for: exercise, context: context)
        XCTAssertEqual(ghosts.map(\.id), [set1.id, set3.id])
        XCTAssertEqual(ghosts.map(\.setNumber), [1, 3])
        XCTAssertEqual(ghosts[1].weight, 175, accuracy: 0.01)
    }

    func testSameSpanWeekWindowsMatchElapsedTime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        // Thursday, Jan 4, 2024, 15:00 UTC. Week starts Monday Dec 31.
        let now = calendar.date(from: DateComponents(year: 2024, month: 1, day: 4, hour: 15))!
        let windows = ProgressCalculator.sameSpanWeekWindows(now: now, calendar: calendar)
        let weekStart = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1))!
        // firstWeekday 2 means Monday. Jan 1 2024 is a Monday.
        XCTAssertEqual(windows.start, weekStart)
        XCTAssertEqual(windows.end, now.addingTimeInterval(1))
        let priorStart = calendar.date(byAdding: .day, value: -7, to: weekStart)!
        XCTAssertEqual(windows.priorStart, priorStart)
        XCTAssertEqual(
            windows.priorEnd.timeIntervalSince(windows.priorStart),
            windows.end.timeIntervalSince(windows.start),
            accuracy: 0.001
        )
        XCTAssertLessThan(windows.priorEnd, windows.start)
    }

    func testBodyweightZeroLoadScoresBestRepsAndTotalReps() {
        let session = WorkoutSession(status: .completed)
        let exercise = Exercise(
            name: "Pull-Up",
            muscleGroup: MuscleGroup.back.rawValue,
            equipment: EquipmentType.bodyweight.rawValue,
            movementPattern: MovementPattern.pull.rawValue
        )
        let sessionExercise = SessionExercise(order: 0, session: session, exercise: exercise)
        let straight = SetLog(setNumber: 1, weight: 0, reps: 8, completedAt: .now, sessionExercise: sessionExercise)
        let drop = SetLog(setNumber: 2, weight: 0, reps: 5, isDropset: true, completedAt: .now, sessionExercise: sessionExercise)
        sessionExercise.sets = [straight, drop]
        session.exercises = [sessionExercise]

        let metrics = ProgressCalculator.metrics(for: [sessionExercise], displayUnit: .lbs)
        XCTAssertEqual(metrics.count, 1)
        XCTAssertEqual(metrics[0].peakLoad, 0, accuracy: 0.01)
        XCTAssertEqual(metrics[0].estimatedOneRepMax, 0, accuracy: 0.01)
        XCTAssertEqual(metrics[0].volumeLoad, 0, accuracy: 0.01)
        XCTAssertEqual(metrics[0].bestReps, 8)
        XCTAssertEqual(metrics[0].totalReps, 13)
        XCTAssertTrue(ProgressCalculator.usesRepScoring(metrics))
        XCTAssertEqual(ProgressCalculator.strengthValue(metrics[0], repScoring: true), 8, accuracy: 0.01)
        XCTAssertEqual(ProgressCalculator.progressVolume(metrics[0], repScoring: true), 13, accuracy: 0.01)
    }

    func testRisingBodyweightRepsAreNotStuckFlat() {
        let metrics = (0..<4).map { index in
            ProgressCalculator.SessionMetrics(
                sessionExerciseID: UUID(),
                sessionID: UUID(),
                date: Date(timeIntervalSince1970: Double(index) * 86_400),
                peakLoad: 0,
                volumeLoad: 0,
                estimatedOneRepMax: 0,
                strengthSets: 0,
                hypertrophySets: 3,
                enduranceSets: 0,
                bestReps: 6 + index,
                totalReps: 18 + index * 3
            )
        }
        XCTAssertEqual(PlateauDetectionService.status(from: metrics), .gettingStronger)
    }

    func testPlateauAlertCopyUsesLastFourSessions() {
        let exercise = Exercise(
            name: "Bench Press",
            muscleGroup: MuscleGroup.chest.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.push.rawValue
        )
        var sessions: [WorkoutSession] = []
        for index in 0..<6 {
            let session = WorkoutSession(
                checkedInAt: Date(timeIntervalSince1970: Double(index) * 86_400),
                status: .completed
            )
            let sessionExercise = SessionExercise(order: 0, session: session, exercise: exercise)
            let set = SetLog(setNumber: 1, weight: 185, reps: 5, completedAt: session.checkedInAt, sessionExercise: sessionExercise)
            sessionExercise.sets = [set]
            session.exercises = [sessionExercise]
            sessions.append(session)
        }

        let alerts = PlateauDetectionService.alerts(exercises: [exercise], sessions: sessions, displayUnit: .lbs)
        XCTAssertEqual(alerts.first?.status, .confirmedPlateau)
        XCTAssertEqual(alerts.first?.message, "Last 4 sessions flat.")
        XCTAssertEqual(
            PlateauDetectionService.suggestion(for: .gettingStronger),
            "Keep progressing — recent strength is trending up."
        )
    }

    @MainActor
    func testBodyweightOnlyWeekShowsRepsInsteadOfZeroVolume() {
        let viewModel = ProgressViewModel()
        viewModel.weeklySummary.workoutCount = 1
        viewModel.weeklySummary.bodyweightReps = 42
        viewModel.weeklySummary.priorWeekBodyweightReps = 30
        XCTAssertTrue(viewModel.weekShowsBodyweightReps)
        XCTAssertEqual(viewModel.weekVolumeUnit, "reps")
        XCTAssertEqual(viewModel.weekVolumeAmount, 42, accuracy: 0.01)
        XCTAssertEqual(viewModel.volumeComparisonTakeaway, "Up 40% vs last week so far.")
        XCTAssertNil(viewModel.weekInsightSupportingMessage)
    }

    @MainActor
    func testMixedUnitsKeepLastWeeksWeightedVolume() {
        let viewModel = ProgressViewModel()
        viewModel.weeklySummary.workoutCount = 1
        viewModel.weeklySummary.bodyweightReps = 40
        viewModel.weeklySummary.priorWeekVolume = 5000
        XCTAssertEqual(viewModel.priorWeekVolumeAmount, 5000, accuracy: 0.01)
        XCTAssertEqual(viewModel.priorWeekVolumeUnit, "lbs")
        XCTAssertNil(viewModel.weekInsightVolumePercentChange)
        XCTAssertEqual(
            viewModel.volumeComparisonTakeaway,
            "40 reps this week so far. Last week so far: 5,000 lbs."
        )
    }

    @MainActor
    func testBodyweightMuscleShowsRepsBesideWeightedVolume() {
        let viewModel = ProgressViewModel()
        viewModel.muscleVolumes[.chest] = 4000
        viewModel.muscleVolumes[.back] = 0
        viewModel.muscleBodyweightReps[.back] = 36
        XCTAssertEqual(viewModel.muscleDisplayVolume(for: .back), 36, accuracy: 0.01)
        XCTAssertEqual(viewModel.muscleUnit(for: .back), "reps")
        XCTAssertEqual(viewModel.muscleDisplayVolume(for: .chest), 4000, accuracy: 0.01)
    }

    @MainActor
    func testWeekTakeawayLabelsTheComparisonAsSoFar() {
        let viewModel = ProgressViewModel()
        viewModel.weeklySummary.totalVolume = 1200
        viewModel.weeklySummary.priorWeekVolume = 1000
        XCTAssertEqual(viewModel.volumeComparisonTakeaway, "Up 20% vs last week so far.")
    }

    func testCardioValidationRejectsHugeDurations() {
        let set = SetLog(setNumber: 1, weight: 0, reps: 0, durationSeconds: 60, completedAt: nil)
        XCTAssertTrue(set.isValidToLog(isCardio: true))
        set.durationMinutes = 9_999
        XCTAssertEqual(set.durationMinutes, SetLog.maxCardioMinutes)
        XCTAssertTrue(set.isValidToLog(isCardio: true))
    }

    @MainActor
    func testClaimAttachesUnownedPhoneDataOnceAndHidesItAfterSignOut() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let exercise = Exercise(
            name: "Bench Press",
            muscleGroup: MuscleGroup.chest.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.push.rawValue
        )
        context.insert(exercise)
        try context.save()
        XCTAssertEqual(exercise.ownerUID, "")

        AccountScope.setUID("account-a")
        defer { AccountScope.setUID(nil) }
        try AccountScope.claimUnownedRecords(uid: "account-a", context: context)
        XCTAssertEqual(exercise.ownerUID, "account-a")
        XCTAssertTrue(AccountScope.shows(exercise.ownerUID))

        let later = Exercise(
            name: "Row",
            muscleGroup: MuscleGroup.back.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.pull.rawValue
        )
        XCTAssertEqual(later.ownerUID, "account-a")

        AccountScope.setUID("account-b")
        try AccountScope.claimUnownedRecords(uid: "account-b", context: context)
        XCTAssertEqual(exercise.ownerUID, "account-a")
        XCTAssertFalse(AccountScope.shows(exercise.ownerUID))

        AccountScope.setUID(nil)
        XCTAssertFalse(AccountScope.shows(exercise.ownerUID))
    }

    @MainActor
    func testStartTrainingMarksTheSignedInAccountOnboarded() {
        let account = AccountSession.shared
        let uid = "onboarding-account"
        let key = AccountScope.onboardingKey(for: uid)
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            if let previous {
                UserDefaults.standard.set(previous, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
            AccountScope.setUID(nil)
            account.refreshOnboarding()
        }

        AccountScope.setUID(uid)
        UserDefaults.standard.removeObject(forKey: key)
        account.refreshOnboarding()
        XCTAssertFalse(account.onboardingComplete)

        account.completeOnboarding()
        XCTAssertTrue(account.onboardingComplete)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: key))
    }

    @MainActor
    func testDuplicateLibraryIDsDoNotTrapSyncLookup() throws {
        let shared = UUID()
        let first = Exercise(id: shared, name: "Bench Press", muscleGroup: "Chest", equipment: "Barbell", movementPattern: "push")
        let second = Exercise(id: shared, name: "Bench Press", muscleGroup: "Chest", equipment: "Barbell", movementPattern: "push")
        let keyed = AccountSyncService.keyedByID([first, second], id: \.id)
        XCTAssertEqual(keyed.count, 1)
        XCTAssertTrue(keyed[shared] === first)
    }

    @MainActor
    func testCollapseKeepsLoggedSessionsAndOnePresetSplit() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let uid = "repair-account"
        AccountScope.setUID(uid)
        defer { AccountScope.setUID(nil) }

        let keptExercise = Exercise(name: "Bench Press", muscleGroup: "Chest", equipment: "Barbell", movementPattern: "push")
        let extraExercise = Exercise(name: "Bench Press", muscleGroup: "Chest", equipment: "Barbell", movementPattern: "push")
        keptExercise.ownerUID = uid
        extraExercise.ownerUID = uid
        context.insert(keptExercise)
        context.insert(extraExercise)

        let keptSplit = WorkoutSplit(name: "Arnold Split", splitDescription: "Six day", daysPerWeek: 6, isPreset: true, isActive: true)
        let extraSplit = WorkoutSplit(name: "Arnold Split", splitDescription: "Six day", daysPerWeek: 6, isPreset: true, isActive: false)
        keptSplit.ownerUID = uid
        extraSplit.ownerUID = uid
        context.insert(keptSplit)
        context.insert(extraSplit)

        let keptDay = WorkoutTemplate(name: "Chest/Back A", isCustom: false, isPreset: true, dayIndex: 0, split: keptSplit)
        let extraDay = WorkoutTemplate(name: "Chest/Back A", isCustom: false, isPreset: true, dayIndex: 0, split: extraSplit)
        keptDay.ownerUID = uid
        extraDay.ownerUID = uid
        context.insert(keptDay)
        context.insert(extraDay)

        let session = WorkoutSession(checkedOutAt: .now, status: .completed, templateName: "Chest/Back A", template: keptDay)
        session.ownerUID = uid
        context.insert(session)
        let logged = SessionExercise(order: 0, plannedSets: 3, plannedRepsMin: 8, plannedRepsMax: 12, session: session, exercise: keptExercise)
        logged.ownerUID = uid
        context.insert(logged)
        try context.save()

        let changed = try LibraryRepair.collapseDuplicates(uid: uid, context: context)
        XCTAssertTrue(changed)

        let splits = try context.fetch(FetchDescriptor<WorkoutSplit>())
        XCTAssertEqual(splits.count, 1)
        XCTAssertEqual(splits.first?.name, "Arnold Split")
        XCTAssertEqual(splits.first?.isActive, true)

        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(exercises.count, 1)

        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.template?.name, "Chest/Back A")
        XCTAssertEqual(sessions.first?.exercises.first?.exercise?.name, "Bench Press")
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: Schema(FitnessTrackerSchema.allTypes),
            configurations: configuration
        )
    }
}
