import Foundation
import SwiftData

/// Canonical lift in the exercise library (preset or user-created).
@Model
final class Exercise {
    /// Stable identifier used when joining templates and session logs.
    var id: UUID
    var name: String
    /// `MuscleGroup.rawValue` (e.g. `"Chest"`).
    var muscleGroup: String
    /// Other `MuscleGroup.rawValue`s this lift meaningfully trains. Empty when the lift is isolation-only.
    /// Default keeps stores created before this field readable.
    var secondaryMuscleGroups: [String] = []
    /// `MuscleEmphasis.rawValue` when the lift biases part of the primary group. Empty when there is no regional bias.
    /// Default keeps stores created before this field readable.
    var emphasisRegion: String = ""
    /// `EquipmentType.rawValue` (e.g. `"Barbell"`).
    var equipment: String
    /// `MovementPattern.rawValue` (e.g. `"push"`).
    var movementPattern: String
    /// Search aliases (e.g. `"RDL"` for Romanian Deadlift).
    var aliases: [String]
    /// `true` when the user created this lift; bundled library rows are `false`.
    var isCustom: Bool
    var createdAt: Date
    /// Firebase account that owns this row. Empty until the phone data is claimed.
    var ownerUID: String = ""

    @Relationship(deleteRule: .nullify, inverse: \TemplateExercise.exercise)
    var templateUsages: [TemplateExercise]

    @Relationship(deleteRule: .nullify, inverse: \SessionExercise.exercise)
    var sessionUsages: [SessionExercise]

    var muscleGroupEnum: MuscleGroup? { MuscleGroup(rawValue: muscleGroup) }
    var equipmentEnum: EquipmentType? { EquipmentType(rawValue: equipment) }
    var movementPatternEnum: MovementPattern? { MovementPattern(rawValue: movementPattern) }
    var emphasisRegionEnum: MuscleEmphasis? {
        let trimmed = emphasisRegion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return MuscleEmphasis(rawValue: trimmed)
    }

    /// Secondary groups that resolve to a known muscle and are not the primary group.
    var secondaryMuscleGroupEnums: [MuscleGroup] {
        var seen = Set<MuscleGroup>()
        var result: [MuscleGroup] = []
        for raw in secondaryMuscleGroups {
            guard let group = MuscleGroup(rawValue: raw), group != .cardio else { continue }
            if let primary = muscleGroupEnum, group == primary { continue }
            if seen.insert(group).inserted {
                result.append(group)
            }
        }
        return result
    }

    /// Duration-based logging (minutes entered at workout time), not weight/reps.
    var isCardio: Bool { movementPatternEnum == .cardio }

    init(
        id: UUID = UUID(),
        name: String,
        muscleGroup: String,
        equipment: String,
        movementPattern: String,
        aliases: [String] = [],
        isCustom: Bool = false,
        createdAt: Date = .now,
        secondaryMuscleGroups: [String] = [],
        emphasisRegion: String = ""
    ) {
        self.id = id
        self.name = name
        self.muscleGroup = muscleGroup
        self.equipment = equipment
        self.movementPattern = movementPattern
        self.aliases = aliases
        self.isCustom = isCustom
        self.createdAt = createdAt
        self.secondaryMuscleGroups = secondaryMuscleGroups
        self.emphasisRegion = emphasisRegion
        self.ownerUID = AccountScope.currentUID
        self.templateUsages = []
        self.sessionUsages = []
    }
}
