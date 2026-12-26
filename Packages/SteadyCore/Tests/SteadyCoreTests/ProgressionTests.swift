import XCTest
@testable import SteadyCore

final class ProgressionTests: XCTestCase {
    var content: BundledContent {
        if ContentTests.content == nil { ContentTests.content = try! BundledContent(directory: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Generated")) }
        return ContentTests.content
    }

    /// Beginner B (retired), week 1, Full Body A, goblet squat: 2 x 10-12 at RPE 6.
    var goblet: PlannedExercise {
        PlannedExercise(slot: RetiredBeginnerFixture.gobletSlot)
    }

    func h(_ w: Double, _ reps: [Int], rpe: Double? = nil, sets: Int = 2, top: Int = 12, min: Int = 10,
           maxRPE: Double? = 6, light: Bool = false) -> ExerciseHistory {
        ExerciseHistory(date: .now, sets: reps.map { LoggedSet(weight: w, reps: $0, rpe: rpe) }, targetSets: sets,
                        targetTop: Array(repeating: top, count: sets), targetMin: Array(repeating: min, count: sets),
                        maxRPE: maxRPE, light: light)
    }

    /// A planned exercise with fixed reps, like the RW workbooks (3 x 6, then 3 x 8 from week 5).
    func fixed(_ reps: Int, sets: Int = 3) -> PlannedExercise {
        PlannedExercise(moduleExerciseId: "back_squat", name: "Back squat", id: 1, sets: sets, repMin: reps, repMax: reps,
                        restSeconds: 180)
    }

    func testFirstTimeIsByFeel() {
        let s = Progression.suggest(for: goblet, exercise: content.library["goblet_squat"], history: [], oneRepMaxes: [:])
        XCTAssertEqual(s.kind, .byFeel)
        XCTAssertNil(s.weight)
        XCTAssertTrue(s.reason.contains("10-12"))
    }

    func testIncreaseHoldRetryDeload() {
        let ex = content.library["goblet_squat"]
        // Every rep once: hold and do it again. Twice in a row at the same weight: add the step.
        let once = Progression.suggest(for: goblet, exercise: ex, history: [h(12, [12, 12])], oneRepMaxes: [:])
        XCTAssertEqual(once.kind, .hold)
        XCTAssertEqual(once.weight, 12)
        XCTAssertFalse(once.needsConfirmation)
        let up = Progression.suggest(for: goblet, exercise: ex, history: [h(12, [12, 12]), h(12, [12, 12])], oneRepMaxes: [:])
        XCTAssertEqual(up.weight, 14.5)
        XCTAssertEqual(up.kind, .increase)
        XCTAssertTrue(up.needsConfirmation)
        XCTAssertEqual(Progression.suggest(for: goblet, exercise: ex, history: [h(12, [12, 11])], oneRepMaxes: [:]).kind, .hold)
        XCTAssertEqual(Progression.suggest(for: goblet, exercise: ex, history: [h(12, [9, 8])], oneRepMaxes: [:]).kind, .retry)
        let d = Progression.suggest(for: goblet, exercise: ex, history: [h(20, [9, 8]), h(20, [8, 8])], oneRepMaxes: [:])
        XCTAssertEqual(d.kind, .deload)
        XCTAssertEqual(d.weight, 17.5)
        // One set short but the reps were there: hold, not a miss.
        XCTAssertEqual(Progression.suggest(for: goblet, exercise: ex, history: [h(12, [12])], oneRepMaxes: [:]).kind, .hold)
        // One set short and below the minimum: a miss.
        XCTAssertEqual(Progression.suggest(for: goblet, exercise: ex, history: [h(12, [8])], oneRepMaxes: [:]).kind, .retry)
    }

    func testShortSessionsNeverCutTheWeight() {
        let ex = content.library["goblet_squat"]
        let twoShort = Progression.suggest(for: goblet, exercise: ex, history: [h(20, [12]), h(20, [11])], oneRepMaxes: [:])
        XCTAssertEqual(twoShort.kind, .hold)
        XCTAssertEqual(twoShort.weight, 20)
        // A short session between two misses doesn't add up to "missed twice in a row".
        let mixed = Progression.suggest(for: goblet, exercise: ex, history: [h(20, [8, 8]), h(20, [12])], oneRepMaxes: [:])
        XCTAssertEqual(mixed.kind, .hold)
        XCTAssertEqual(ExerciseHistory(date: .now, sets: [], targetSets: 2, targetTop: [12], targetMin: [10], maxRPE: nil).outcome, .short)
    }

    func testSmallLiftsGetTheSmallStep() {
        let ex = content.library["lateral_raise"]
        XCTAssertEqual(Progression.increment(for: ex), 1)
        let s = Progression.suggest(for: goblet, exercise: ex, history: [h(6, [12, 12]), h(6, [12, 12])], oneRepMaxes: [:],
                                    increment: Progression.increment(for: ex))
        XCTAssertEqual(s.weight, 7)
        XCTAssertEqual(Progression.increment(for: content.library["side_lying_external_rotation"]), 1)
        XCTAssertEqual(Progression.increment(for: content.library["face_pull"]), 1)
        // Your own choice in Settings, never more than the upper-body step.
        let steps = WeightSteps(upper: 2, lower: 5, small: 2.5)
        XCTAssertEqual(steps.step(for: ex), 2)
        XCTAssertEqual(WeightSteps(small: 0.5).step(for: ex), 0.5)
    }

    func testOpenWorkoutsUseTheSquatStepForSquats() {
        // The same rule decides the step wherever the lift is done.
        let steps = WeightSteps(upper: 2.5, lower: 5, small: 1)
        XCTAssertEqual(steps.step(for: content.library["back_squat"]), 5)
        XCTAssertEqual(steps.step(for: content.library["goblet_squat"]), 2.5)
        XCTAssertEqual(steps.step(for: nil), 2.5)
        let barbell = Exercise.custom(id: "custom-1", name: "Belt squat", primaryMuscle: "quads", secondaryMuscle: nil,
                                      equipment: ["barbell"], loadable: true, unilateral: false, timed: false)
        XCTAssertEqual(steps.step(for: barbell), 2.5)
        let cable = Exercise.custom(id: "custom-2", name: "Cable Y raise", primaryMuscle: "shoulders", secondaryMuscle: nil,
                                    equipment: ["cable"], loadable: true, unilateral: false, timed: false)
        XCTAssertEqual(steps.step(for: cable), 1)
    }

    func testTooHardDoesNotCountAsHittingTop() {
        let s = Progression.suggest(for: goblet, exercise: content.library["goblet_squat"],
                                    history: [h(12, [12, 12], rpe: 9)], oneRepMaxes: [:])
        XCTAssertEqual(s.kind, .hold)
    }

    func testTwoGoodSessionsInARowAtTheSameWeight() {
        let ex = content.library["goblet_squat"]
        func next(_ history: [ExerciseHistory]) -> LoadSuggestion {
            Progression.suggest(for: goblet, exercise: ex, history: history, oneRepMaxes: [:])
        }
        // Just went up: a good session at the new weight is the first of two, not the second.
        XCTAssertEqual(next([h(12, [12, 12]), h(14.5, [12, 12])]).kind, .hold)
        // A good session after a miss at the same weight is only one in a row.
        XCTAssertEqual(next([h(12, [9, 9]), h(12, [12, 12])]).kind, .hold)
        // A session that fell short of the top breaks the run.
        XCTAssertEqual(next([h(12, [12, 12]), h(12, [12, 11]), h(12, [12, 12])]).kind, .hold)
        XCTAssertEqual(next([h(12, [12, 11]), h(12, [12, 12]), h(12, [12, 12])]).weight, 14.5)
    }

    func testEasierSessionsHoldAndAreLookedPast() {
        let ex = content.library["goblet_squat"]
        func next(_ history: [ExerciseHistory], light: Bool = false) -> LoadSuggestion {
            Progression.suggest(for: goblet, exercise: ex, history: history, oneRepMaxes: [:], lightToday: light)
        }
        // Easy week, Low energy or a lowered load today: same weight, even after two good sessions.
        let easy = next([h(12, [12, 12]), h(12, [12, 12])], light: true)
        XCTAssertEqual(easy.kind, .hold)
        XCTAssertEqual(easy.weight, 12)
        // Two missed sessions don't drop the weight in an easy week either.
        XCTAssertEqual(next([h(20, [9, 8]), h(20, [8, 8])], light: true).weight, 20)
        // An easy-week session between two good ones neither counts nor breaks the run.
        XCTAssertEqual(next([h(12, [12, 12]), h(12, [12, 12], light: true)]).kind, .hold)
        XCTAssertEqual(next([h(12, [12, 12]), h(12, [8, 8], light: true), h(12, [12, 12])]).weight, 14.5)
        // A lighter session (after a break, or "lower the load") doesn't set the next weight.
        XCTAssertEqual(next([h(20, [12, 11]), h(18, [12, 12], light: true)]).weight, 20)
        // Only easier sessions so far: go from the last one, and hold.
        XCTAssertEqual(next([h(10, [12, 12], light: true), h(10, [12, 12], light: true)]).kind, .hold)
    }

    func testMoreRepsTodayHoldsTheWeight() {
        let ex = content.library["back_squat"]
        // Weeks 1-4 at 3 x 6, week 5 at 3 x 8: hold while the reps go up.
        let six = { (w: Double) in self.h(w, [6, 6, 6], sets: 3, top: 6, min: 6, maxRPE: nil) }
        let eight = { (w: Double) in self.h(w, [8, 8, 8], sets: 3, top: 8, min: 8, maxRPE: nil) }
        let jump = Progression.suggest(for: fixed(8), exercise: ex, history: [six(60), six(60)], oneRepMaxes: [:])
        XCTAssertEqual(jump.kind, .hold)
        XCTAssertEqual(jump.weight, 60)
        // The first session at 8 reps is one good session; the second makes two.
        XCTAssertEqual(Progression.suggest(for: fixed(8), exercise: ex, history: [six(60), six(60), eight(60)],
                                           oneRepMaxes: [:]).kind, .hold)
        XCTAssertEqual(Progression.suggest(for: fixed(8), exercise: ex, history: [six(60), eight(60), eight(60)],
                                           oneRepMaxes: [:]).weight, 65)
        // Fewer reps today than in the good sessions: they still count.
        XCTAssertEqual(Progression.suggest(for: fixed(6), exercise: ex, history: [eight(60), eight(60)],
                                           oneRepMaxes: [:]).weight, 65)
        // A pyramid (11, 9, 7, 5) compares set by set.
        let pyramid = ExerciseHistory(date: .now, sets: [11, 9, 7, 5].map { LoggedSet(weight: 40, reps: $0) }, targetSets: 4,
                                      targetTop: [11, 9, 7, 5], targetMin: [11, 9, 7, 5], maxRPE: nil)
        var same = fixed(5, sets: 4)
        same.reps = .perSet([11, 9, 7, 5])
        XCTAssertTrue(pyramid.targetsCover(same))
        same.reps = .perSet([12, 10, 8, 6])
        XCTAssertFalse(pyramid.targetsCover(same))
    }

    func testEffortTapSpeedsUpOrHolds() {
        let ex = content.library["back_squat"]
        // Programs in reps in reserve store the ceiling as RPE: 1-2 RIR is RPE 9.
        let easy = h(60, [8, 8, 8], rpe: 7, sets: 3, top: 8, min: 8, maxRPE: 9)
        XCTAssertTrue(easy.feltEasy)
        let fast = Progression.suggest(for: fixed(8), exercise: ex, history: [easy], oneRepMaxes: [:])
        XCTAssertEqual(fast.kind, .increase)
        XCTAssertEqual(fast.weight, 65)
        // On plan, or not rated: wait for the second session.
        XCTAssertFalse(h(60, [8, 8, 8], rpe: 8, sets: 3, top: 8, min: 8, maxRPE: 9).feltEasy)
        XCTAssertFalse(h(60, [8, 8, 8], sets: 3, top: 8, min: 8, maxRPE: 9).feltEasy)
        // An RPE 6 program can't be "clearly easier" than planned with the RPE 6-10 taps.
        XCTAssertFalse(h(12, [12, 12], rpe: 6).feltEasy)
        // Harder than planned holds, even after a good session before it.
        let hard = h(60, [8, 8, 8], rpe: 10, sets: 3, top: 8, min: 8, maxRPE: 9)
        let held = Progression.suggest(for: fixed(8), exercise: ex,
                                       history: [h(60, [8, 8, 8], sets: 3, top: 8, min: 8, maxRPE: 9), hard], oneRepMaxes: [:])
        XCTAssertEqual(held.kind, .hold)
        XCTAssertEqual(held.code, .rirTooLow)
    }

    func testTopSetAndBackOffsKeepTheirOwnSlots() {
        let top = ["top-1", "top-2"], backOff = ["back-1", "back-2", "back-3"]
        XCTAssertEqual(Progression.slotSets([top, backOff], index: 0, count: 2), top)
        XCTAssertEqual(Progression.slotSets([top, backOff], index: 1, count: 2), backOff)
        // A past session without that slot doesn't count for it.
        XCTAssertEqual(Progression.slotSets([top], index: 1, count: 2), [])
        // One slot today: every set of that exercise, as before.
        XCTAssertEqual(Progression.slotSets([top, backOff], index: 0, count: 1), top + backOff)
    }

    func testLowerBodyMainLiftsJumpFive() {
        XCTAssertEqual(Progression.increment(for: content.library["back_squat"]), 5)
        XCTAssertEqual(Progression.increment(for: content.library["bench_press"]), 2.5)
        XCTAssertEqual(Progression.increment(for: content.library["leg_extension"]), 1)
    }

    func testPercentProgramsUseOneRepMax() {
        let squat = PlannedExercise(slot: content.program("rw-12-week")!.weeks[0].workouts[0].slots[0])
        let s = Progression.suggest(for: squat, exercise: content.library["back_squat"], history: [], oneRepMaxes: ["squat": 140])
        XCTAssertEqual(s.kind, .percent)
        XCTAssertEqual(s.weight, 115)                   // 82.5% of 140 = 115.5 -> 115
        var swapped = squat
        swapped.exerciseId = "goblet_squat"            // swap: %1RM no longer applies
        XCTAssertEqual(Progression.suggest(for: swapped, exercise: content.library["goblet_squat"], history: [],
                                           oneRepMaxes: ["squat": 140]).kind, .byFeel)
    }

    func testWarmupRamp() {
        XCTAssertEqual(Progression.warmupSets(working: 100).map(\.weight), [20, 40, 60, 72.5])
        XCTAssertEqual(Progression.warmupSets(working: 20), [])
    }

    func testSessionVersions() throws {
        let wo = RetiredBeginnerFixture.week5FullBodyA
        let lib = content.library
        let std = SessionBuilder.build(wo, version: .standard, library: lib)
        XCTAssertEqual(std.count, wo.slots.count)
        let low = SessionBuilder.build(wo, version: .lowEnergy, library: lib)
        XCTAssertTrue(low.allSatisfy { $0.sets <= 2 })
        XCTAssertEqual(low[0].effortMax, std[0].effortMax! - 1)
        let ex = SessionBuilder.build(wo, version: .express, library: lib)
        XCTAssertTrue(ex.allSatisfy { $0.isMainLift && $0.sets <= 2 })
        let min = SessionBuilder.build(wo, version: .minimum, library: lib)
        XCTAssertEqual(min.count, 3)
        XCTAssertTrue(SessionBuilder.corePatterns.contains(lib[min[2].exerciseId]!.pattern))
        XCTAssertLessThan(SessionBuilder.estimatedMinutes(min, version: .minimum),
                          SessionBuilder.estimatedMinutes(std, version: .standard))
    }

    func testTargets() {
        XCTAssertEqual(goblet.targetReps(set: 0), 12)
        XCTAssertEqual(goblet.minimumReps(set: 1), 10)
    }
}
