import Foundation
import SwiftData

/// Actual performance for one set: weight, reps, warmup flag.
///
/// `weight` is stored in `weightUnit` (`WeightUnit.rawValue`) — the unit chosen in Settings
/// at log time. Convert with `WeightUnit.convert(_:to:)` before mixing historical rows
/// that may have been logged under a different unit.
@Model
final class SetLog {
    var id: UUID
    var setNumber: Int
    var weight: Double
    /// `"lbs"` or `"kg"`.
    var weightUnit: String
    var reps: Int
    /// Rate of perceived exertion (1–10). `nil` until the lifter selects a value.
    var rpe: Int?
    /// Logged duration for cardio exercises (`nil` for strength sets).
    var durationSeconds: Int?
    var isWarmup: Bool
    /// Dropset continuation after a working set. Default keeps older stores open after this property was added.
    var isDropset: Bool = false
    var completedAt: Date?
    var ownerUID: String = ""

    var sessionExercise: SessionExercise?

    var volume: Double { weight * Double(reps) }

    static let maxCardioMinutes = 300
    static let maxReps = 100
    static let maxWeight = 2000.0

    var durationMinutes: Int {
        get { max(0, (durationSeconds ?? 0) / 60) }
        set {
            let minutes = min(max(newValue, 0), Self.maxCardioMinutes)
            durationSeconds = minutes > 0 ? minutes * 60 : nil
        }
    }

    var hasLoggedDuration: Bool { (durationSeconds ?? 0) > 0 }

    /// User tapped Log and entered valid strength data (bodyweight may be 0).
    /// Dropsets count: they are logged work and add volume. Warm-ups do not.
    var countsTowardStrengthAnalytics: Bool {
        guard completedAt != nil, !isWarmup else { return false }
        return reps > 0 && weight >= 0
    }

    /// Peak load and estimated 1RM. A drop is supposed to be lighter, so dropsets stay out of those PRs.
    var countsTowardPeakAndEstimatedMax: Bool {
        countsTowardStrengthAnalytics && !isDropset
    }

    /// User tapped Log and entered cardio duration.
    var countsTowardCardioAnalytics: Bool {
        guard completedAt != nil, !isWarmup else { return false }
        return hasLoggedDuration
    }

    func isValidToLog(isCardio: Bool) -> Bool {
        if isCardio {
            let minutes = durationMinutes
            return minutes >= 1 && minutes <= Self.maxCardioMinutes
        }
        return reps > 0 && reps <= Self.maxReps && weight >= 0 && weight <= Self.maxWeight
    }

    /// Heavier set after converting both into `unit`. Raw stored numbers are not comparable across lbs and kg.
    static func heaviest(_ sets: [SetLog], in unit: WeightUnit) -> SetLog? {
        sets.max { lhs, rhs in
            lhs.unit.convert(lhs.weight, to: unit) < rhs.unit.convert(rhs.weight, to: unit)
        }
    }

    /// True when this completed working set is lighter than the same set number from the prior session.
    /// Same-day set-to-set drops are normal (fatigue / straight sets) and are not flagged.
    /// Dropsets are lighter on purpose and never show this warning.
    func isRegression(previousInSession: SetLog?, ghostSet: SetLog?, displayUnit: WeightUnit) -> Bool {
        guard countsTowardStrengthAnalytics, !isDropset else { return false }
        // `previousInSession` is ignored on purpose — comparing set 2 to set 1 painted normal workouts red.
        _ = previousInSession
        guard let ghostSet, ghostSet.countsTowardPeakAndEstimatedMax else { return false }

        let currentWeight = unit.convert(weight, to: displayUnit)
        let baselineWeight = ghostSet.unit.convert(ghostSet.weight, to: displayUnit)
        return currentWeight + 0.001 < baselineWeight
    }

    var unit: WeightUnit {
        get { WeightUnit(rawValue: weightUnit) ?? .lbs }
        set { weightUnit = newValue.rawValue }
    }

    /// Epley estimated 1RM: `weight × (1 + reps/30)`. Not defined for 0 reps.
    var estimatedOneRepMax: Double {
        guard reps > 0 else { return weight }
        return weight * (1 + Double(reps) / 30.0)
    }

    /// About 20% lighter than `weight`, snapped to a gym plate step, and always below the source when possible.
    static func suggestedDropWeight(from weight: Double, unit: WeightUnit) -> Double {
        guard weight > 0 else { return 0 }
        let step = unit == .kg ? 2.5 : 5.0
        let reduced = weight * 0.8
        var suggested = (reduced / step).rounded() * step
        if suggested >= weight {
            suggested = weight - step
        }
        return max(suggested, 0)
    }

    /// Warm-up and dropset cannot both be true.
    func applyDropset(_ dropset: Bool) {
        isDropset = dropset
        if dropset {
            isWarmup = false
        }
    }

    /// Warm-up and dropset cannot both be true.
    func applyWarmup(_ warmup: Bool) {
        isWarmup = warmup
        if warmup {
            isDropset = false
        }
    }

    init(
        id: UUID = UUID(),
        setNumber: Int,
        weight: Double, 
        weightUnit: String = WeightUnit.lbs.rawValue,
        reps: Int,
        rpe: Int? = nil,
        durationSeconds: Int? = nil,
        isWarmup: Bool = false,
        isDropset: Bool = false,
        completedAt: Date? = .now,
        sessionExercise: SessionExercise? = nil
    ) {
        self.id = id
        self.setNumber = setNumber
        self.weight = weight
        self.weightUnit = weightUnit
        self.reps = reps
        self.rpe = rpe
        self.durationSeconds = durationSeconds
        self.isWarmup = isWarmup
        self.isDropset = isDropset && !isWarmup
        self.completedAt = completedAt
        self.ownerUID = AccountScope.currentUID
        self.sessionExercise = sessionExercise
    }
}
