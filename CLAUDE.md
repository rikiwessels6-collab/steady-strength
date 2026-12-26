# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Steady Strength: a native iOS app (SwiftUI, iOS 17+, SwiftData), one install per person on their own iPhone. No accounts, no server, all data on-device behind Face ID. The work lives on the `steady-strength` branch. The repo's default branch is an unrelated, abandoned cricket PWA (the repo is now `rikiwessels6-collab/steady-strength`). `fitness-tracker/` at the root is also leftover from that.

## Environment constraints

- The cloud sandbox has **no Swift/Xcode**. Swift is only verified by GitHub Actions (macos-15). Write Swift carefully and read CI logs (`gh api repos/<owner>/<repo>/actions/jobs/<id>/logs`, or `mcp__github__get_job_logs`) to fix failures.
- Python (importer) and Node (relay) can run locally.
- `gh` cannot change repo settings or read Actions settings through the proxy; use it for reads, runs and logs.

## Commands

```bash
python3 -m unittest discover -s tools/importer                 # importer tests
(cd tools/importer && python3 -m unittest test_importer.SomeClass.test_name)   # single Python test
python3 tools/importer/import_programs.py                      # regenerate Resources/Generated (needs openpyxl)
(cd relay && npm install && npm run typecheck && npm test)     # plate relay
swift test --package-path Packages/SteadyCore                  # core logic (macOS only)
swift test --package-path Packages/SteadyCore --filter SleepTests/testX   # single core test
xcodegen generate                                              # creates SteadyStrength.xcodeproj (gitignored) from project.yml
xcodebuild test -scheme SteadyStrength -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SteadyStrengthTests/FeatureTests/testBackupRoundTrip   # single app test
```

## Architecture

- **`Packages/SteadyCore`**: all pure logic, no UI, tested with `swift test`. Programs and exercise models, session building and versions, progression, substitution, nutrition targets, readiness, weekly volume and summary, panel and plate parsing, sleep. New logic goes here first so CI can test it quickly.
- **`App/`**: SwiftUI views, SwiftData models (`Model/Models.swift`), services (HealthKit, reminders, photos, export/import).
- **Bundled content flow**: `Resources/Source/*.xlsx` (never edited) → `tools/importer` → `Resources/Generated/*.json` (committed, bundled). CI regenerates and fails on any diff, so **never hand-edit `Resources/Generated`**; change the importer (`catalogue_meta.py`, `steady_programs.py`, `coach_decisions.json`) and regenerate.
- **Food was removed (Dec 2026)**: the app is workouts only. There is no Food tab, food card, meal reminders, calorie or protein targets on screen, barcode scanning, food search or food widgets. The SwiftData food models (`FoodEntry`, `SavedFood`, `SavedMeal`, `Recipe`, `MealDraftRecord`, `NutritionPlan`) and the food settings stay in `Persistence.schema`, `DataExport` and `DataImport` so data logged before still opens and round-trips through backups; don't remove them without a migration. `MealReminderService.clearAll()` clears any meal nudges still scheduled. The SteadyCore food logic and `Resources/Foods`, `Resources/Restaurants` are no longer used by the app (not bundled) but are still built and tested by CI.
- **`ContentStore`** loads the JSON once and merges the user's `CustomExercise` rows into `content.library` (via `BundledContent.adding`). Always read exercises through `store.content`, not the raw JSON.
- **Data lifecycle is spread over several files.** Adding or changing a SwiftData model means updating all of: `Persistence.schema`, `Persistence.eraseAll`, `DataExport.Snapshot`, and `DataImport.apply` (backup/restore must round-trip; `AppTests/FeatureTests.swift` covers it). New stored properties need default values (lightweight migration). New export fields should be optional so old backup files still decode.
- **Programs vs open workouts**: a program session is built by `WorkoutPlanner.plan` from a program workout; an "open workout" (`WorkoutLog.isFreestyle`) lists its own exercises in `freeExerciseIds` and does not advance the program.
- **One set of progression rules**: weights for every program (built-in, Right Shoulder, programs you build, open workouts) come from `Progression.suggest`. The weekly plan (phase, reps in reserve, lower-fatigue weeks) is defined once in the importer (`steady_programs.py` `PHASES`); programs built in the app read it back from `programs.json` through `ProgramRules` (on unless the program's "Steady Strength progression" switch is off). Don't give a program its own phases or progression text. The engine adds weight after two good sessions in a row at the same weight (or one rated clearly easy), holds when today's reps are higher than in those sessions, and treats easy (deload) weeks, Low energy and lowered-load sessions as light: they hold and don't count. An exercise in two slots of one session (top set and back-offs) takes its history slot by slot.
- **Optional parts**: `showExtraTrackers` (Settings > Extra trackers) hides Daily habits, fasting and supplements on Progress. Nil `showExtraTrackers` is decided once by `SettingsUpkeep` (on only if water, fasting or supplement entries exist). Hiding never deletes data. Exercise cues marked "drafted - coach to review" are hidden (`Exercise.shownCues`). Check-in sleep and steps come from Apple Health only. The app lock never locks while a workout is in progress (`LockPolicy.workoutInProgress`) and defaults to 5 minutes.
- **Goal**: `GoalSwitch` (in `GoalChangeView.swift`) saves the goal and still keeps the hidden `NutritionPlan` in step with it.
- **Plate relay** (`relay/`, Cloudflare Worker): the in-app plate photo feature was removed (Dec 2026), so the app no longer calls it. The Worker and its deploy workflow are left as they are; do not modify them.

## CI and releases

- `ci.yml` runs on pushes to `steady-strength`: importer, relay, then iOS (SteadyCore tests, app unit tests, UI tests, screenshot tour). A new push **cancels in-progress runs** on that branch, so do not push while you need a run to finish.
- **TestFlight**: after CI is green, push that commit to the `testflight` branch (`git push --force origin steady-strength:refs/heads/testflight`; force is fine there, deleting the branch is blocked). `testflight.yml` archives unsigned with Xcode 26, adds entitlements with `codesign`, then uploads with an App Store Connect API key (secrets live in GitHub; never ask for or handle them in chat). Build number is the run number. If the runner is cancelled for capacity, push a new commit. TestFlight builds expire after 90 days.
- **Never run `deploy-relay.yml` and do not modify `relay/`**: pushes touching `relay/` on `steady-strength` deploy automatically.

## Swift gotchas learned here

- `if a < b, c > d` parses as generics; use `&&`.
- Do not read a property inside a mutating closure on the same value (runtime "access conflict"); copy to a local first.
- SwiftData batch `context.delete(model: SetLog.self)` fails (SetLog requires a workout); delete workouts and sets one by one.
- `TextField(value:)` with live clamping breaks typing; use the text-based `WeightField`.
- Python text-splicing of Swift has corrupted files before; re-read the result.

## Product rules

- Health data stays on the phone and the app has no server of its own (barcode lookups went with food); progress photos are never analysed or uploaded.
- No medical claims and no invented clinical content; use cautious, non-prescriptive wording (summaries are observations, not advice). Programs carry a reviewed/draft status (`contentStatus`), and the five `ss-*` programs are marked reviewed on the owner's authority.
- Not being built: Apple Watch, Strava, subscriptions, cloud sync, widgets, LiDAR plate depth (needs on-device testing), exercise video hosting.
