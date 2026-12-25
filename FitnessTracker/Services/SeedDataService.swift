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
        let storedVersion = defaults.integer(forKey: SettingsKeys.seedVersion)

        do {
            var exerciseProbe = FetchDescriptor<Exercise>()
            exerciseProbe.fetchLimit = 1
            var splitProbe = FetchDescriptor<WorkoutSplit>()
            splitProbe.fetchLimit = 1
            let hasExercises = !(try context.fetch(exerciseProbe)).isEmpty
            let hasSplits = !(try context.fetch(splitProbe)).isEmpty

            // UserDefaults can say "already seeded" after a store reset or failed migration.
            // If the library is empty, load presets again so Workouts → Active Split has choices.
            if defaults.bool(forKey: SettingsKeys.hasSeededPresetData), hasExercises, hasSplits {
                if storedVersion < currentSeedVersion {
                    try migrate(fromVersion: storedVersion, context: context)
                    try context.save()
                    defaults.set(currentSeedVersion, forKey: SettingsKeys.seedVersion)
                }
                return nil
            }

            if hasExercises, !hasSplits {
                if storedVersion < currentSeedVersion {
                    try migrate(fromVersion: storedVersion, context: context)
                }
                try seedProgramUsingExistingExercises(context: context)
                try context.save()
                defaults.set(true, forKey: SettingsKeys.hasSeededPresetData)
                defaults.set(currentSeedVersion, forKey: SettingsKeys.seedVersion)
                return nil
            }

            if hasExercises {
                if storedVersion < currentSeedVersion {
                    try migrate(fromVersion: storedVersion, context: context)
                    try context.save()
                }
                defaults.set(true, forKey: SettingsKeys.hasSeededPresetData)
                defaults.set(currentSeedVersion, forKey: SettingsKeys.seedVersion)
                return nil
            }

            // Empty store (often after a migration reset) — ignore the old seed flag and load presets.
            try seed(context: context)
            try context.save()
            defaults.set(true, forKey: SettingsKeys.hasSeededPresetData)
            defaults.set(currentSeedVersion, forKey: SettingsKeys.seedVersion)
        } catch {
            if defaults.bool(forKey: SettingsKeys.hasSeededPresetData) {
                return "The exercise library couldn't be updated. Workouts already on this phone were left as they are."
            }
            return "The exercise library couldn't be loaded. Try opening the app again."
        }
        return nil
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
        let existing = try context.fetch(FetchDescriptor<Exercise>())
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
        let existing = try context.fetch(FetchDescriptor<Exercise>())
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
        insertSplits(file.splits, exercisesByName: exercisesByName, context: context)
        insertStarterTemplates(file.starterTemplates, exercisesByName: exercisesByName, context: context)
    }

    /// Rebuilds preset splits/starters when exercises still exist but the program library was wiped.
    private static func seedProgramUsingExistingExercises(context: ModelContext) throws {
        let file = try loadPresetFile()
        let existing = try context.fetch(FetchDescriptor<Exercise>())
        var exercisesByName: [String: Exercise] = [:]
        for exercise in existing {
            if exercisesByName[exercise.name] == nil {
                exercisesByName[exercise.name] = exercise
            }
        }
        insertSplits(file.splits, exercisesByName: exercisesByName, context: context)
        var starterProbe = FetchDescriptor<WorkoutTemplate>(
            predicate: #Predicate { $0.isStarterTemplate == true }
        )
        starterProbe.fetchLimit = 1
        if try context.fetch(starterProbe).isEmpty {
            insertStarterTemplates(file.starterTemplates, exercisesByName: exercisesByName, context: context)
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
    ) {
        for dto in dtos {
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
    ) {
        for (index, dto) in dtos.enumerated() {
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
