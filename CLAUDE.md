# FitnessTracker

Local-first iOS 17+ workout app for iPhone and iPad: SwiftUI, SwiftData, Swift Charts. Dark mode only. See `README.md` for architecture and the data model.

## Project rules
- Templates are blueprints; sessions are immutable history. Editing a template must never rewrite past sessions.
- `project.yml` (XcodeGen) is the source of truth for the Xcode project. Change it there, then run `xcodegen generate`.
- Design tokens live in `FitnessTracker/Views/Theme.swift` and `FitnessTracker/Views/GymTheme.swift`. The `Theme.swift` at the repo root is not part of the app target.

## Agents
Defined in `Agents/` (`.claude/agents` is a symlink to it).
- `ui-designer`: builds and edits SwiftUI screens and components.
- `ui-reviewer`: audits UI and reports issues; never edits files.

## UI workflow
For visual or interaction changes, the main session runs this loop:
1. **Design**: delegate to `ui-designer` with the goal, the screens involved, and any constraints.
2. **Review**: pass `ui-reviewer` the list of changed files and the designer's summary.
3. **Fix**: send High issues back to `ui-designer`, then have `ui-reviewer` check those fixes. Stop after two fix rounds and report anything still open.
4. **Build**: run the build command below and fix any errors.
5. **Report**: summarise what changed, the build result, and the Medium and Low issues left for the user to decide on.

Skip the loop for trivial edits, such as a copy change or a single token value: make the edit directly, then build.
Run the steps in order, and never have two agents editing the same files at once.

## Build and test
Run from the repo root:

```sh
xcodebuild build -project FitnessTracker.xcodeproj -scheme FitnessTracker -destination 'platform=iOS Simulator,name=iPhone 17'
xcodebuild test -project FitnessTracker.xcodeproj -scheme FitnessTracker -destination 'platform=iOS Simulator,name=iPhone 17'
```

Run the tests too when a change touches models, services, or view models.
