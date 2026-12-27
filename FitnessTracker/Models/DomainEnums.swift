import Foundation

/// UserDefaults / AppStorage keys. Later UI agents should read and write only these.
enum SettingsKeys {
    /// `"lbs"` (default) or `"kg"`. See `WeightUnit`.
    static let weightUnit = "settings.weightUnit"
    /// Set `true` after the user finishes split onboarding.
    static let hasCompletedOnboarding = "settings.hasCompletedOnboarding"
    /// Set `true` after `SeedDataService` inserts bundled presets.
    static let hasSeededPresetData = "settings.hasSeededPresetData"
    /// Integer version of the last successful seed (`SeedDataService.currentSeedVersion`).
    static let seedVersion = "settings.seedVersion"
    /// Local push for confirmed plateaus (Progress tab). Default `true`.
    static let plateauNotificationsEnabled = "settings.plateauNotificationsEnabled"
    /// Display name for the user's custom victory character (Photos import). Empty = default Arc.
    static let victoryCharacterName = "settings.victoryCharacterName"
    /// Email saved while a sign-in link is outstanding, so the same phone can finish sign-in.
    static let pendingSignInEmail = "account.pendingSignInEmail"
}

/// Stored and displayed weight unit. Logged `SetLog.weight` values are in this unit at log time
/// (`SetLog.weightUnit` records which one was active).
enum WeightUnit: String, Codable, CaseIterable, Identifiable {
    case lbs
    case kg

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .lbs: return "Pounds (lbs)"
        case .kg: return "Kilograms (kg)"
        }
    }

    var abbreviation: String { rawValue }

    /// Convert a weight from this unit into `other`.
    func convert(_ value: Double, to other: WeightUnit) -> Double {
        if self == other { return value }
        switch (self, other) {
        case (.lbs, .kg):
            return value * 0.45359237
        case (.kg, .lbs):
            return value / 0.45359237
        default:
            return value
        }
    }
}

/// Primary muscle group for library filtering, heatmaps, and plateau aggregation.
enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
    case chest = "Chest"
    case back = "Back"
    case shoulders = "Shoulders"
    case biceps = "Biceps"
    case triceps = "Triceps"
    case quadriceps = "Quadriceps"
    case hamstrings = "Hamstrings"
    case glutes = "Glutes"
    case calves = "Calves"
    case core = "Core"
    case forearms = "Forearms"
    case neck = "Neck"
    case cardio = "Cardio"

    var id: String { rawValue }
}

/// A named part of a muscle group that a lift can bias. Stored as `rawValue` on `Exercise`.
enum MuscleEmphasis: String, Codable, CaseIterable, Identifiable {
    case upperChest = "Upper chest"
    case midChest = "Mid chest"
    case lowerChest = "Lower chest"
    case upperBack = "Upper back"
    case lats = "Lats"
    case lowerBack = "Lower back"
    case frontShoulders = "Front shoulders"
    case sideShoulders = "Side shoulders"
    case rearShoulders = "Rear shoulders"
    case bicepsLongHead = "Biceps long head"
    case bicepsShortHead = "Biceps short head"
    case tricepsLongHead = "Triceps long head"
    case tricepsLateralHead = "Triceps lateral head"
    case gluteMax = "Glute max"
    case gluteMedius = "Glute medius"
    case gastrocnemius = "Gastrocnemius"
    case soleus = "Soleus"
    case upperAbs = "Upper abs"
    case lowerAbs = "Lower abs"
    case obliques = "Obliques"
    case forearmFlexors = "Forearm flexors"
    case forearmExtensors = "Forearm extensors"
    case neckFlexors = "Neck flexors"
    case neckExtensors = "Neck extensors"

    var id: String { rawValue }

    /// Muscle group this region belongs to.
    var muscleGroup: MuscleGroup {
        switch self {
        case .upperChest, .midChest, .lowerChest: return .chest
        case .upperBack, .lats, .lowerBack: return .back
        case .frontShoulders, .sideShoulders, .rearShoulders: return .shoulders
        case .bicepsLongHead, .bicepsShortHead: return .biceps
        case .tricepsLongHead, .tricepsLateralHead: return .triceps
        case .gluteMax, .gluteMedius: return .glutes
        case .gastrocnemius, .soleus: return .calves
        case .upperAbs, .lowerAbs, .obliques: return .core
        case .forearmFlexors, .forearmExtensors: return .forearms
        case .neckFlexors, .neckExtensors: return .neck
        }
    }

    static func regions(for group: MuscleGroup) -> [MuscleEmphasis] {
        allCases.filter { $0.muscleGroup == group }
    }

    /// Asset suffix for the emphasis mask on a given plate. Nil when that side has no mask.
    func heatmapAssetName(front: Bool) -> String? {
        switch (self, front) {
        case (.upperChest, true): return "UpperChest"
        case (.midChest, true): return "MidChest"
        case (.lowerChest, true): return "LowerChest"
        case (.upperBack, false): return "UpperBack"
        case (.lats, false): return "Lats"
        case (.lowerBack, false): return "LowerBack"
        case (.frontShoulders, true): return "FrontShoulders"
        case (.sideShoulders, _): return "SideShoulders"
        case (.rearShoulders, false): return "RearShoulders"
        case (.bicepsLongHead, true): return "BicepsLongHead"
        case (.bicepsShortHead, true): return "BicepsShortHead"
        case (.tricepsLongHead, false): return "TricepsLongHead"
        case (.tricepsLateralHead, false): return "TricepsLateralHead"
        case (.gluteMax, false): return "GluteMax"
        case (.gluteMedius, false): return "GluteMedius"
        case (.gastrocnemius, _): return "Gastrocnemius"
        case (.soleus, _): return "Soleus"
        case (.upperAbs, true): return "UpperAbs"
        case (.lowerAbs, true): return "LowerAbs"
        case (.obliques, true): return "Obliques"
        case (.forearmFlexors, true): return "ForearmFlexors"
        case (.forearmExtensors, false): return "ForearmExtensors"
        case (.neckFlexors, true): return "NeckFlexors"
        case (.neckExtensors, false): return "NeckExtensors"
        default: return nil
        }
    }

    /// Source-pixel Y span of this region's mask, unioned across the plates that show it.
    var maskVerticalBounds: (CGFloat, CGFloat) {
        switch self {
        case .upperChest: return (231, 278)
        case .midChest: return (254, 310)
        case .lowerChest: return (286, 333)
        case .upperBack: return (175, 312)
        case .lats: return (242, 450)
        case .lowerBack: return (380, 517)
        case .frontShoulders: return (210, 292)
        case .sideShoulders: return (209, 295)
        case .rearShoulders: return (207, 293)
        case .bicepsLongHead: return (287, 425)
        case .bicepsShortHead: return (285, 423)
        case .tricepsLongHead: return (283, 429)
        case .tricepsLateralHead: return (285, 431)
        case .gluteMax: return (514, 624)
        case .gluteMedius: return (494, 551)
        case .gastrocnemius: return (787, 925)
        case .soleus: return (865, 1013)
        case .upperAbs: return (333, 419)
        case .lowerAbs: return (432, 523)
        case .obliques: return (335, 515)
        case .forearmFlexors: return (419, 547)
        case .forearmExtensors: return (421, 569)
        case .neckFlexors: return (159, 229)
        case .neckExtensors: return (141, 223)
        }
    }
}

/// Equipment tag used in the exercise picker.
enum EquipmentType: String, Codable, CaseIterable, Identifiable {
    case barbell = "Barbell"
    case dumbbell = "Dumbbell"
    case cable = "Cable"
    case machine = "Machine"
    case bodyweight = "Bodyweight"
    case kettlebell = "Kettlebell"
    case band = "Band"
    case smithMachine = "Smith Machine"
    case ezBar = "EZ Bar"
    case trapBar = "Trap Bar"
    case medicineBall = "Medicine Ball"
    case suspension = "Suspension"
    case other = "Other"

    var id: String { rawValue }
}

/// Movement pattern from the plan: push / pull / hinge / squat / core / carry, plus cardio and olympic.
enum MovementPattern: String, Codable, CaseIterable, Identifiable {
    case push
    case pull
    case hinge
    case squat
    case core
    case carry
    case cardio
    case olympic

    var id: String { rawValue }

    var displayName: String { rawValue.capitalized }
}

/// `WorkoutSession.statusRaw` values.
enum SessionStatus: String, Codable, CaseIterable, Identifiable {
    case inProgress
    case completed
    case skipped

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .inProgress: return "In Progress"
        case .completed: return "Completed"
        case .skipped: return "Skipped"
        }
    }
}

/// Strength trend label for a single lift, computed by `PlateauDetectionService` from
/// recent peak load, volume, and e1RM, and shown on the Progress tab. Cases run best to
/// worst: improving (`gettingStronger`, `buildingCapacity`), stalling (`plateauing`,
/// `confirmedPlateau`), declining (`takingADip`), or `insufficientData` when there isn't
/// enough history yet.
enum ProgressStatus: String, Codable, CaseIterable, Identifiable {
    case gettingStronger
    case buildingCapacity
    case plateauing
    case confirmedPlateau
    case takingADip
    case insufficientData

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gettingStronger: return "Getting Stronger"
        case .buildingCapacity: return "Building Capacity"
        case .plateauing: return "Plateauing"
        case .confirmedPlateau: return "Confirmed Plateau"
        case .takingADip: return "Taking a Dip"
        case .insufficientData: return "Need More Data"
        }
    }
}
