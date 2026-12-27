import SwiftData
import XCTest
@testable import FitnessTracker

@MainActor
final class LiftMuscleTargetsTests: XCTestCase {
    func testSquatPresetIncludesGlutesAsSecondary() throws {
        let squat = try presetExercise(named: "Squat")
        XCTAssertEqual(squat.muscleGroup, MuscleGroup.quadriceps.rawValue)
        XCTAssertTrue(
            squat.secondaryMuscles?.contains(MuscleGroup.glutes.rawValue) == true,
            "Squat should list Glutes as a secondary muscle"
        )
    }

    func testInclinePressEmphasizesUpperChestAndFlatBenchDoesNot() throws {
        let incline = try presetExercise(named: "Incline Bench Press")
        let inclineDB = try presetExercise(named: "Incline Dumbbell Press")
        let flat = try presetExercise(named: "Bench Press")

        XCTAssertEqual(incline.emphasisRegion, MuscleEmphasis.upperChest.rawValue)
        XCTAssertEqual(inclineDB.emphasisRegion, MuscleEmphasis.upperChest.rawValue)
        XCTAssertNotEqual(flat.emphasisRegion, MuscleEmphasis.upperChest.rawValue)
    }

    func testCustomExerciseWithNoSecondariesShowsOnlyPrimary() {
        let exercise = Exercise(
            name: "My Curl",
            muscleGroup: MuscleGroup.biceps.rawValue,
            equipment: EquipmentType.dumbbell.rawValue,
            movementPattern: MovementPattern.pull.rawValue,
            isCustom: true
        )
        let targets = LiftMuscleTargets(exercise: exercise)
        XCTAssertEqual(targets.primary, .biceps)
        XCTAssertTrue(targets.secondary.isEmpty)
        XCTAssertNil(targets.emphasis)
        XCTAssertEqual(targets.litGroups, [.biceps])
        XCTAssertTrue(targets.lightsFront)
        XCTAssertFalse(targets.lightsBack)
    }

    func testExistingStoreOpensAfterNewExerciseFields() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LiftMuscleTargets-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let storeURL = directory.appendingPathComponent("FitnessTracker.store")
        let schema = Schema(FitnessTrackerSchema.allTypes)

        do {
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
            )
            let context = ModelContext(container)
            let exercise = Exercise(
                name: "Legacy Curl",
                muscleGroup: MuscleGroup.biceps.rawValue,
                equipment: EquipmentType.dumbbell.rawValue,
                movementPattern: MovementPattern.pull.rawValue,
                isCustom: true
            )
            context.insert(exercise)
            try context.save()
        }

        let reopened = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
        )
        let fetched = try reopened.mainContext.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].name, "Legacy Curl")
        XCTAssertEqual(fetched[0].secondaryMuscleGroups, [])
        XCTAssertEqual(fetched[0].emphasisRegion, "")
        let targets = LiftMuscleTargets(exercise: fetched[0])
        XCTAssertEqual(targets.litGroups, [.biceps])
    }

    func testPresetMigrationFillsBundledLiftsAndLeavesCustomAlone() throws {
        let schema = Schema(FitnessTrackerSchema.allTypes)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = container.mainContext

        let presetSquat = Exercise(
            name: "Squat",
            muscleGroup: MuscleGroup.quadriceps.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.squat.rawValue,
            isCustom: false
        )
        let customSquat = Exercise(
            name: "Squat",
            muscleGroup: MuscleGroup.quadriceps.rawValue,
            equipment: EquipmentType.barbell.rawValue,
            movementPattern: MovementPattern.squat.rawValue,
            isCustom: true
        )
        context.insert(presetSquat)
        context.insert(customSquat)
        try context.save()

        try SeedDataService.fillPresetMuscleTargets(in: context)
        try context.save()

        XCTAssertTrue(presetSquat.secondaryMuscleGroups.contains(MuscleGroup.glutes.rawValue))
        XCTAssertTrue(customSquat.secondaryMuscleGroups.isEmpty)
        XCTAssertEqual(customSquat.emphasisRegion, "")
    }

    private func presetExercise(named name: String) throws -> PresetExerciseDTO {
        let bundles = [Bundle.main, Bundle(for: LiftMuscleTargetsTests.self)]
        let url = bundles.compactMap { $0.url(forResource: "PresetData", withExtension: "json") }.first
        let resolved = try XCTUnwrap(url, "PresetData.json should be in the app bundle")
        let data = try Data(contentsOf: resolved)
        let file = try JSONDecoder().decode(PresetDataFile.self, from: data)
        return try XCTUnwrap(file.exercises.first { $0.name == name })
    }
}
