# Models

SwiftData `@Model` types for FitnessTracker. All are registered in `FitnessTrackerSchema.allTypes`.

The data has two halves. The **plan** side describes what the user intends to do, and the **history** side records what they actually did. `Exercise` is the shared library both halves point to.

```
            PLAN (what you intend to do)                 HISTORY (what you actually did)

WorkoutSplit ──cascade──▶ WorkoutTemplate ──nullify──▶ WorkoutSession ──cascade──▶ SessionExercise ──cascade──▶ SetLog
 "PPL, 6 days"             "Push Day"                    "Tue Dec 9, 6:02pm"         "Bench: plan 3×8–12"        "185 lb × 10"
                               │                                                            │
                            cascade                                                         │
                               ▼                                                            │
                         TemplateExercise ─────────▶  Exercise  ◀──────────────────────────┘
                         "Bench, 3×8–12, 90s rest"   "Bench Press, Chest, Barbell, push"
                                                     (shared library; nullify both ways)

ProgressPhoto: standalone, linked to the rest only by calendar date
```

## Types

| Model | Role |
|---|---|
| `WorkoutSplit` | Weekly program (PPL, Upper/Lower). At most one is `isActive`. |
| `WorkoutTemplate` | One split day, starter template, or custom routine. |
| `TemplateExercise` | Exercise slot in a template: target sets, reps, rest. |
| `Exercise` | Lift in the library (preset or custom). |
| `WorkoutSession` | One gym visit: check-in, check-out, status. |
| `SessionExercise` | An exercise as performed, with planned targets copied from the template. |
| `SetLog` | One set: weight, unit, reps, RPE, duration, warmup, `completedAt`. |
| `ProgressPhoto` | Photo for a calendar day, stored externally on device. |

## Delete rules

- **Plan side cascades.** Deleting a split removes its templates. Deleting a template removes its exercise slots.
- **Template → session nullifies.** Deleting a template keeps past workouts. `WorkoutSession.templateName` preserves the title.
- **Exercise nullifies.** Deleting a lift leaves old templates and sessions intact.
- **History side cascades.** Deleting a session removes its exercises, and those remove their sets.

## Lifecycle

1. **Seed:** `SeedDataService` loads `PresetData.json` into exercises, splits, and templates.
2. **Onboarding:** the user activates a split and assigns `assignedWeekdays` to its templates.
3. **Check-in** (`SessionViewModel.checkIn`): creates a `WorkoutSession` and copies each `TemplateExercise` into a `SessionExercise`. Later template edits don't rewrite history. Empty `SetLog`s are prefilled with weights from the last completed session.
4. **Logging** (`markSetComplete`): validates the set and stamps `completedAt`.
5. **Analytics:** `ProgressCalculator` and `PlateauDetectionService` read only `loggedWorkingSets` (completed, non-warmup), grouped by `Exercise` and muscle group.

## Conventions

- Enums are stored as raw strings (`statusRaw`, `muscleGroup`, `weightUnit`) and exposed through typed wrappers (`status`, `muscleGroupEnum`, `unit`). See `DomainEnums.swift`.
- `SetLog.weight` is stored in the unit active when it was logged. Convert with `WeightUnit.convert(_:to:)` before comparing sets.
- Settings live in `UserDefaults` under `SettingsKeys`, not in SwiftData.
- Every model is `final`. SwiftData models aren't subclassed, and `final` allows direct method calls.
