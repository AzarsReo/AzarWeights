import Foundation
import SwiftData

/// Loads bundled `PresetData.json` into SwiftData on first launch.
enum SeedDataService {
    static let currentSeedVersion = 3

    /// Returns a message when presets could not be loaded. The seed version advances only after a successful save.
    @discardableResult
    static func seedIfNeeded(in container: ModelContainer) -> String? {
        let defaults = UserDefaults.standard
        let context = ModelContext(container)
        let seededKey = scopedKey(SettingsKeys.hasSeededPresetData)
        let versionKey = scopedKey(SettingsKeys.seedVersion)
        let storedVersion = defaults.integer(forKey: versionKey)

        do {
            let exercises = try context.fetch(FetchDescriptor<Exercise>()).filter { AccountScope.shows($0.ownerUID) }
            let splits = try context.fetch(FetchDescriptor<WorkoutSplit>()).filter { AccountScope.shows($0.ownerUID) }
            let hasExercises = !exercises.isEmpty
            let hasSplits = !splits.isEmpty

            // UserDefaults can say "already seeded" after a store reset or failed migration.
            // If the library is empty, load presets again so Workouts → Active Split has choices.
            if defaults.bool(forKey: seededKey), hasExercises, hasSplits {
                if storedVersion < currentSeedVersion {
                    try migrate(fromVersion: storedVersion, context: context)
                    try context.save()
                    defaults.set(currentSeedVersion, forKey: versionKey)
                }
                return nil
            }

            if hasExercises, !hasSplits {
                if storedVersion < currentSeedVersion {
                    try migrate(fromVersion: storedVersion, context: context)
                }
                try seedProgramUsingExistingExercises(context: context)
                try context.save()
                defaults.set(true, forKey: seededKey)
                defaults.set(currentSeedVersion, forKey: versionKey)
                return nil
            }

            if hasExercises {
                if storedVersion < currentSeedVersion {
                    try migrate(fromVersion: storedVersion, context: context)
                    try context.save()
                }
                defaults.set(true, forKey: seededKey)
                defaults.set(currentSeedVersion, forKey: versionKey)
                return nil
            }

            // Empty store (often after a migration reset) — ignore the old seed flag and load presets.
            try seed(context: context)
            try context.save()
            defaults.set(true, forKey: seededKey)
            defaults.set(currentSeedVersion, forKey: versionKey)
        } catch {
            if defaults.bool(forKey: seededKey) {
                return "The exercise library couldn't be updated. Workouts already on this phone were left as they are."
            }
            return "The exercise library couldn't be loaded. Try opening the app again."
        }
        return nil
    }

    /// Signed-in accounts keep their own seed flags so a second account still gets the preset library.
    private static func scopedKey(_ base: String) -> String {
        let uid = AccountScope.currentUID
        return uid.isEmpty ? base : base + "." + uid
    }

    private static func migrate(fromVersion: Int, context: ModelContext) throws {
        let file = try loadPresetFile()
        if fromVersion < 2 {
            try migrateToVersion2(file: file, context: context)
        }
        if fromVersion < 3 {
            try fillPresetMuscleTargets(file: file, context: context)
        }
    }

    private static func migrateToVersion2(file: PresetDataFile, context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<Exercise>()).filter { AccountScope.shows($0.ownerUID) }
        var byName: [String: Exercise] = [:]
        for exercise in existing {
            let key = exercise.name.lowercased()
            if byName[key] == nil {
                byName[key] = exercise
            }
        }

        for dto in file.exercises where dto.movementPattern == MovementPattern.cardio.rawValue {
            let key = dto.name.lowercased()
            if byName[key] == nil {
                let exercise = exercise(from: dto)
                context.insert(exercise)
                byName[key] = exercise
            }
        }

        if let sledPull = byName["sled pull"] {
            sledPull.name = "Prowler Push"
            sledPull.muscleGroup = MuscleGroup.cardio.rawValue
            sledPull.movementPattern = MovementPattern.cardio.rawValue
            byName["prowler push"] = sledPull
        }
    }

    /// Copies secondary muscles and emphasis from the preset library onto matching bundled lifts.
    /// Matches by name. Custom exercises, templates, and sessions are left unchanged.
    static func fillPresetMuscleTargets(in context: ModelContext) throws {
        try fillPresetMuscleTargets(file: try loadPresetFile(), context: context)
    }

    private static func fillPresetMuscleTargets(file: PresetDataFile, context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<Exercise>()).filter { AccountScope.shows($0.ownerUID) }
        var presetsByName: [String: Exercise] = [:]
        for exercise in existing where !exercise.isCustom {
            let key = exercise.name.lowercased()
            if presetsByName[key] == nil {
                presetsByName[key] = exercise
            }
        }

        for dto in file.exercises {
            guard let exercise = presetsByName[dto.name.lowercased()] else { continue }
            exercise.secondaryMuscleGroups = dto.secondaryMuscles ?? []
            exercise.emphasisRegion = dto.emphasisRegion ?? ""
        }
    }

    private static func exercise(from dto: PresetExerciseDTO) -> Exercise {
        Exercise(
            name: dto.name,
            muscleGroup: dto.muscleGroup,
            equipment: dto.equipment,
            movementPattern: dto.movementPattern,
            aliases: dto.aliases ?? [],
            isCustom: false,
            secondaryMuscleGroups: dto.secondaryMuscles ?? [],
            emphasisRegion: dto.emphasisRegion ?? ""
        )
    }

    static func seed(context: ModelContext) throws {
        let file = try loadPresetFile()
        let exercisesByName = insertExercises(file.exercises, context: context)
        try insertSplits(file.splits, exercisesByName: exercisesByName, context: context)
        try insertStarterTemplates(file.starterTemplates, exercisesByName: exercisesByName, context: context)
    }

    /// Rebuilds preset splits/starters when exercises still exist but the program library was wiped.
    private static func seedProgramUsingExistingExercises(context: ModelContext) throws {
        let file = try loadPresetFile()
        let existing = try context.fetch(FetchDescriptor<Exercise>()).filter { AccountScope.shows($0.ownerUID) }
        var exercisesByName: [String: Exercise] = [:]
        for exercise in existing {
            if exercisesByName[exercise.name] == nil {
                exercisesByName[exercise.name] = exercise
            }
        }
        try insertSplits(file.splits, exercisesByName: exercisesByName, context: context)
        let starters = try context.fetch(FetchDescriptor<WorkoutTemplate>()).filter {
            $0.isStarterTemplate && AccountScope.shows($0.ownerUID)
        }
        if starters.isEmpty {
            try insertStarterTemplates(file.starterTemplates, exercisesByName: exercisesByName, context: context)
        }
    }

    private static func loadPresetFile() throws -> PresetDataFile {
        guard let url = Bundle.main.url(forResource: "PresetData", withExtension: "json") else {
            throw SeedError.missingResource
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(PresetDataFile.self, from: data)
    }

    @discardableResult
    private static func insertExercises(
        _ dtos: [PresetExerciseDTO],
        context: ModelContext
    ) -> [String: Exercise] {
        var map: [String: Exercise] = [:]
        var seen = Set<String>()

        for dto in dtos {
            let key = dto.name.lowercased()
            guard seen.insert(key).inserted else { continue }

            let exercise = exercise(from: dto)
            context.insert(exercise)
            map[dto.name] = exercise
        }
        return map
    }

    private static func insertSplits(
        _ dtos: [PresetSplitDTO],
        exercisesByName: [String: Exercise],
        context: ModelContext
    ) throws {
        let existingNames = Set(
            try context.fetch(FetchDescriptor<WorkoutSplit>())
                .filter { AccountScope.shows($0.ownerUID) || $0.ownerUID.isEmpty }
                .map { $0.name.lowercased() }
        )
        for dto in dtos {
            guard !existingNames.contains(dto.name.lowercased()) else { continue }
            let split = WorkoutSplit(
                name: dto.name,
                splitDescription: dto.description,
                daysPerWeek: dto.daysPerWeek,
                isPreset: true,
                isActive: false
            )
            context.insert(split)

            for (index, templateDTO) in dto.templates.enumerated() {
                let template = WorkoutTemplate(
                    name: templateDTO.name,
                    isCustom: false,
                    isPreset: true,
                    isStarterTemplate: false,
                    dayIndex: index,
                    assignedWeekdays: templateDTO.suggestedWeekdays ?? [],
                    split: split
                )
                context.insert(template)
                attachExercises(templateDTO.exercises, to: template, exercisesByName: exercisesByName, context: context)
            }
        }
    }

    private static func insertStarterTemplates(
        _ dtos: [PresetTemplateDTO],
        exercisesByName: [String: Exercise],
        context: ModelContext
    ) throws {
        let existingNames = Set(
            try context.fetch(FetchDescriptor<WorkoutTemplate>())
                .filter { $0.isStarterTemplate && (AccountScope.shows($0.ownerUID) || $0.ownerUID.isEmpty) }
                .map { $0.name.lowercased() }
        )
        for (index, dto) in dtos.enumerated() {
            guard !existingNames.contains(dto.name.lowercased()) else { continue }
            let template = WorkoutTemplate(
                name: dto.name,
                isCustom: false,
                isPreset: true,
                isStarterTemplate: true,
                dayIndex: index,
                assignedWeekdays: []
            )
            context.insert(template)
            attachExercises(dto.exercises, to: template, exercisesByName: exercisesByName, context: context)
        }
    }

    private static func attachExercises(
        _ slots: [PresetTemplateExerciseDTO],
        to template: WorkoutTemplate,
        exercisesByName: [String: Exercise],
        context: ModelContext
    ) {
        for (index, slot) in slots.enumerated() {
            guard let exercise = exercisesByName[slot.name] else {
                assertionFailure("Preset references unknown exercise: \(slot.name)")
                continue
            }
            let row = TemplateExercise(
                order: index,
                targetSets: slot.targetSets,
                targetRepsMin: slot.targetRepsMin,
                targetRepsMax: slot.targetRepsMax,
                restSeconds: slot.restSeconds ?? 90,
                template: template,
                exercise: exercise
            )
            context.insert(row)
        }
    }

    enum SeedError: Error {
        case missingResource
    }
}

struct PresetDataFile: Codable {
    let exercises: [PresetExerciseDTO]
    let splits: [PresetSplitDTO]
    let starterTemplates: [PresetTemplateDTO]
}

struct PresetExerciseDTO: Codable {
    let name: String
    let muscleGroup: String
    let equipment: String
    let movementPattern: String
    let aliases: [String]?
    let secondaryMuscles: [String]?
    let emphasisRegion: String?
}

struct PresetSplitDTO: Codable {
    let name: String
    let description: String
    let daysPerWeek: Int
    let templates: [PresetTemplateDTO]
}

struct PresetTemplateDTO: Codable {
    let name: String
    let suggestedWeekdays: [Int]?
    let exercises: [PresetTemplateExerciseDTO]
}

struct PresetTemplateExerciseDTO: Codable {
    let name: String
    let targetSets: Int
    let targetRepsMin: Int
    let targetRepsMax: Int
    let restSeconds: Int?
}
