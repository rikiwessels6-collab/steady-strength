import XCTest
@testable import SteadyCore

/// Repo-root/Resources/Generated, found relative to this file.
private let generated: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Resources/Generated")

final class ContentTests: XCTestCase {
    static var content: BundledContent!

    override class func setUp() {
        super.setUp()
        content = try! BundledContent(directory: generated)
    }

    var content: BundledContent { Self.content }

    func testAllProgramsDecode() {
        XCTAssertEqual(content.programs.count, 14)
        let slots = content.programs.flatMap { $0.weeks.flatMap { $0.workouts.flatMap(\.slots) } }
        XCTAssertEqual(slots.count, 3652)
        XCTAssertFalse(slots.contains { if case .unknown = $0.reps.scheme { return true } else { return false } })
    }

    func testEverySlotIsInTheLibrary() {
        for p in content.programs {
            for w in p.weeks { for wo in w.workouts { for s in wo.slots {
                XCTAssertNotNil(content.library[s.exerciseId], "\(p.id) \(s.exercise)")
            } } }
        }
    }

    func testProgramShapes() throws {
        let b = try XCTUnwrap(content.program("ss-strength-foundations"))
        XCTAssertEqual(b.sessionsPerWeek, 3...3)
        XCTAssertEqual(b.weeks.first?.workouts.map(\.name), ["Full Body A", "Full Body B", "Full Body C"])
        let twelve = try XCTUnwrap(content.program("rw-12-week"))
        XCTAssertEqual(twelve.sessionsPerWeek, 5...6)
        XCTAssertTrue(twelve.requiresOneRepMax)
        XCTAssertFalse(b.requiresOneRepMax)
    }

    func testGuidePrograms() throws {
        let ids = ["ss-strength-foundations", "ss-build-and-grow", "ss-lower-body-focus", "ss-muscle-builder-pro", "ss-strong-for-life", "ss-full-body-hypertrophy-2day"]
        for id in ids {
            let p = try XCTUnwrap(content.program(id), id)
            XCTAssertEqual(p.weeks.count, 12, id)
            XCTAssertNotNil(p.description)
            XCTAssertTrue(p.weeks.allSatisfy { w in w.workouts.allSatisfy { $0.slots.allSatisfy { $0.effort?.type == .rir } } })
        }
        let life = try XCTUnwrap(content.program("ss-strong-for-life"))
        XCTAssertEqual(life.weeks[0].workouts.map { $0.optional ?? false }, [false, false, true])
        // Two-day plan skips the optional C; three-day plan includes it.
        XCTAssertEqual(life.session(at: 2, includeOptional: false)?.week.number, 2)
        XCTAssertEqual(life.session(at: 2, includeOptional: true)?.workout.name, "Full Body C")
        let hypertrophy = try XCTUnwrap(content.program("ss-full-body-hypertrophy-2day"))
        XCTAssertEqual(hypertrophy.sessionsPerWeek, 2...2)
        XCTAssertEqual(hypertrophy.weeks[0].workouts.map(\.name), ["Full Body A", "Full Body B"])
        let grow = try XCTUnwrap(content.program("ss-build-and-grow"))
        XCTAssertEqual(grow.weeks[3].lowFatigueOptional, true)
        XCTAssertEqual(grow.weeks[0].workouts[0].slots.first?.exerciseId, "bench_press")
        XCTAssertEqual(grow.weeks[0].workouts[0].slots.first?.isMainLift, true)
    }

    func testRetiredProgramsMoveToCurrentOnes() throws {
        XCTAssertEqual(RetiredPrograms.replacement(for: "beginner-12wk-option-a", in: content)?.id, "ss-strength-foundations")
        XCTAssertEqual(RetiredPrograms.replacement(for: "beginner-12wk-option-b", in: content)?.id, "ss-strength-foundations")
        XCTAssertEqual(RetiredPrograms.replacement(for: "beginner-12wk-option-c", in: content)?.id, "ss-build-and-grow")
        XCTAssertEqual(RetiredPrograms.replacement(for: "beginner-12wk-option-d", in: content)?.id, "ss-build-and-grow")
        // Current programs and ones the person built are left alone.
        XCTAssertNil(RetiredPrograms.replacement(for: "ss-strength-foundations", in: content))
        XCTAssertNil(RetiredPrograms.replacement(for: "mine-123", in: content))
        for id in RetiredPrograms.replacements.values { XCTAssertNotNil(content.program(id), id) }
    }

    func testRightShoulderProgram() throws {
        let p = try XCTUnwrap(content.program("ss-right-shoulder-3wk"))
        XCTAssertEqual(p.weeks.count, 3)
        XCTAssertEqual(p.sessionsPerWeek, 4...4)
        XCTAssertEqual(p.weeks[0].workouts[0].slots.count, 15)
        // After the twelfth session the plan is finished, not back at week 1.
        XCTAssertEqual(p.session(at: 11, includeOptional: false)?.week.number, 3)
        XCTAssertNil(p.session(at: 12, includeOptional: false))
        // Stretches and mobility drills don't count as weekly hypertrophy volume.
        let volume = WeeklyVolume.compute(setCounts: ["doorway_stretch": 3, "open_book": 2, "face_pull": 3], library: content.library)
        XCTAssertNil(volume["chest"])
        XCTAssertEqual(volume["upper_back"]?.direct ?? 0, 0)
        XCTAssertEqual(volume["rear_delts"]?.direct, 3)
    }

    func testRightShoulderAndYourOwnProgramsFollowTheBuiltInWeeklyPlan() throws {
        let rules = ProgramRules.weekRules(in: content.programs)
        XCTAssertEqual(rules.count, 12)
        XCTAssertEqual(Array(rules.map(\.rirMin).prefix(2)), [3, 1])
        XCTAssertEqual(rules.indices.filter { rules[$0].lowFatigueOptional }.map { $0 + 1 }, [4, 8])
        // Every built-in Steady Strength program uses the same plan.
        let grow = try XCTUnwrap(content.program("ss-build-and-grow"))
        XCTAssertEqual(ProgramRules.weekRules(from: grow), rules)
        // Right Shoulder is weeks 1-3 of it, on every exercise.
        let shoulder = try XCTUnwrap(content.program("ss-right-shoulder-3wk"))
        XCTAssertEqual(ProgramRules.weekRules(from: shoulder), Array(rules.prefix(3)))
        for week in shoulder.weeks {
            let efforts = Set(week.workouts.flatMap(\.slots).map { $0.effort?.raw ?? "none" })
            XCTAssertEqual(efforts.count, 1, "week \(week.number)")
        }
        // A program you build gets the same weeks, and its weights from the same engine.
        let draft = ProgramDraft(id: "mine-rules", name: "Shoulders", weeks: 4, workouts: [
            WorkoutDraft(name: "Day 1", slots: [SlotDraft(exerciseId: "face_pull", exerciseName: "Face pull", sets: 3, repMin: 12, repMax: 15)]),
        ])
        let mine = try draft.makeProgram(weekRules: rules)
        XCTAssertEqual(ProgramRules.weekRules(from: mine), Array(rules.prefix(4)))
        let slot = try XCTUnwrap(mine.weeks[0].workouts[0].slots.first)
        let planned = PlannedExercise(slot: slot)
        let good = ExerciseHistory(date: .now, sets: Array(repeating: LoggedSet(weight: 10, reps: 15), count: 3),
                                   targetSets: 3, targetTop: [15, 15, 15], targetMin: [12, 12, 12], maxRPE: nil)
        let history = [good, good]   // two good sessions in a row
        let next = Progression.suggest(for: planned, exercise: content.library["face_pull"], history: history, oneRepMaxes: [:])
        XCTAssertEqual(next.kind, .increase)
        XCTAssertEqual(next.weight, 11)   // face pulls are an accessory: the 1 kg step
    }

    func testResumeIndexPicksUpAfterFurthestFinishedSession() throws {
        let p = try XCTUnwrap(content.program("ss-right-shoulder-3wk"))
        XCTAssertNil(p.resumeIndex(finished: []))
        let w2 = p.weeks[1].workouts
        // Finished week 1 and the first two sessions of week 2, in any order: carry on at week 2, session 3.
        let done = p.weeks[0].workouts.map { (week: 1, position: $0.position) } + w2.prefix(2).map { (week: 2, position: $0.position) }
        let idx = try XCTUnwrap(p.resumeIndex(finished: done.reversed()))
        XCTAssertEqual(p.session(at: idx)?.week.number, 2)
        XCTAssertEqual(p.session(at: idx)?.workout.position, w2[2].position)
        // Finished the very last session: nothing to resume.
        let last = try XCTUnwrap(p.weeks.last?.workouts.last)
        XCTAssertNil(p.resumeIndex(finished: [(week: 3, position: last.position)]))
    }

    func testPublicCatalogueContainsOnlyReviewedCorePrograms() {
        let ids = Set(content.catalogue(showDraft: false).map(\.id))
        XCTAssertEqual(ids, ["ss-strength-foundations", "ss-build-and-grow", "ss-lower-body-focus", "ss-muscle-builder-pro", "ss-strong-for-life", "ss-full-body-hypertrophy-2day", "ss-right-shoulder-3wk"])
        // The older source programmes remain available to resolve an existing plan.
        XCTAssertNotNil(content.program("rw-12-week"))
        // A core program written for the owner but not reviewed yet shows only while drafts are shown.
        let draft = try! XCTUnwrap(content.program("ss-stronger-leaner-12wk"))
        XCTAssertTrue(draft.isDraft)
        XCTAssertEqual(Set(content.catalogue(showDraft: true).map(\.id)), ids.union(["ss-stronger-leaner-12wk"]))
    }

    func testRepSchemesAndDisplay() throws {
        let twelve = try XCTUnwrap(content.program("rw-12-week"))
        let pullUp = twelve.weeks[0].workouts[0].slots[4]
        XCTAssertEqual(pullUp.reps.scheme, .range(4, 6))
        XCTAssertEqual(pullUp.reps.display, "4-6")
        XCTAssertNotNil(pullUp.reps.repairedFrom)
        let squat = twelve.weeks[0].workouts[0].slots[0]
        XCTAssertEqual(squat.pct1RM?.lift, "squat")
        XCTAssertEqual(squat.effort?.display, "RPE 7")
        XCTAssertEqual(squat.rest?.display, "3-4 min")
        let foundations = try XCTUnwrap(content.program("ss-strength-foundations"))
        XCTAssertEqual(foundations.weeks[0].workouts[2].slots[0].reps.display, "8-10 each side")
        XCTAssertNil(content.program("beginner-12wk-option-b"))   // retired Dec 2026
    }

    func testEquipmentProfilesAndCheckInDefaults() {
        XCTAssertEqual(content.equipment.profiles.map(\.id), ["full_gym", "basic_gym", "hotel_gym", "home_dumbbells", "travel"])
        XCTAssertEqual(content.checkIn.checkInDay, "Tuesday")
        XCTAssertEqual(content.checkIn.dailyStepsGoal, 10500)
        XCTAssertEqual(content.checkIn.measurementSites.count, 8)
    }

    func testDraftCuesAreHiddenAndCheckedOnesShow() throws {
        let drafts = content.library.values.filter { !$0.isCustom && $0.cuesAwaitingReview }
        XCTAssertFalse(drafts.isEmpty)
        XCTAssertTrue(drafts.allSatisfy { $0.shownCues.isEmpty })
        let checked = content.library.values.filter { !$0.isCustom && !$0.cuesAwaitingReview && !$0.cues.isEmpty }
        XCTAssertFalse(checked.isEmpty)
        XCTAssertTrue(checked.allSatisfy { $0.shownCues == $0.cues })
    }

    func testIntermediate18IsNotOfferedButStillLoadsForAnyoneOnIt() throws {
        XCTAssertNotNil(content.program("rw-intermediate-18wk"))
        for showDraft in [true, false] {
            XCTAssertFalse(content.catalogue(showDraft: showDraft).contains { $0.id == "rw-intermediate-18wk" })
        }
    }
}

final class SubstitutionTests: XCTestCase {
    var content: BundledContent { ContentTests.content }

    override class func setUp() {
        super.setUp()
        if ContentTests.content == nil { ContentTests.content = try! BundledContent(directory: generated) }
    }

    func kit(_ id: String) -> Set<String> { Set(content.equipment.profile(id)!.equipment) }

    /// Same answers as tools/importer/test_importer.py (test_curated_order_wins etc.).
    func testMatchesPythonReference() {
        let lib = content.library
        XCTAssertEqual(Substitution.choose("trap_bar_deadlift", library: lib, available: kit("basic_gym")).id, "deadlift")
        XCTAssertEqual(Substitution.choose("back_squat", library: lib, available: kit("hotel_gym")).id, "goblet_squat")
        XCTAssertEqual(Substitution.choose("bench_press", library: lib, available: kit("travel")).id, "push_up")
        XCTAssertEqual(Substitution.choose("box_jump", library: lib, available: kit("travel")).id, "squat_jump")
        let kept = Substitution.choose("goblet_squat", library: lib, available: kit("full_gym"))
        XCTAssertEqual(kept.id, "goblet_squat")
        XCTAssertEqual(kept.reason, .asWritten)
        let busy = Substitution.choose("leg_press", library: lib, available: kit("full_gym"), exclude: ["leg_press"])
        XCTAssertEqual(busy.id, "hack_squat")   // guide section 5: leg press -> hack squat
        XCTAssertEqual(busy.reason, .coachSwap)
    }

    func testEverySlotHasAnOptionEverywhere() {
        for p in content.programs {
            for w in p.weeks { for wo in w.workouts { for s in wo.slots {
                for prof in content.equipment.profiles {
                    let r = Substitution.choose(s.exerciseId, library: content.library, available: Set(prof.equipment),
                                                maxDifficulty: p.maxSwapDifficulty ?? 3,
                                                slotAlternatives: s.alternativeIds ?? [])
                    XCTAssertNotNil(r.id, "\(p.id) \(s.exercise) at \(prof.id)")
                }
            } } }
        }
    }

    func testAlternativesRequirement() {
        XCTAssertTrue(Substitution.satisfied(["dumbbells/kettlebell"], available: ["kettlebell"]))
        XCTAssertFalse(Substitution.satisfied(["barbell", "rack"], available: ["barbell"]))
        XCTAssertTrue(Substitution.satisfied([], available: []))
    }
}

final class NutritionTests: XCTestCase {
    func testMifflinMatchesWorkbook() {
        // Check-in workbook sample: male, 37, 179 cm, 83 kg, moderate -> BMR 1768.75, TDEE 2741.56
        let s = BodyStats(weightKg: 83, heightCm: 179, age: 37, sex: .male)
        XCTAssertEqual(Nutrition.bmr(s), 1768.75, accuracy: 0.001)
        XCTAssertEqual(Nutrition.tdee(s, .moderate), 2741.5625, accuracy: 0.001)
        let f = BodyStats(weightKg: 68, heightCm: 165, age: 40, sex: .female)
        XCTAssertEqual(Nutrition.bmr(f), 1350.25, accuracy: 0.001)
    }

    func testFatLossIsModerateAndProteinFirst() {
        let f = BodyStats(weightKg: 68, heightCm: 165, age: 40, sex: .female)
        let t = Nutrition.targets(f, activity: .light, goal: .fatLoss, proteinPerKg: 1.8)
        XCTAssertEqual(t.maintenance, 1857)
        XCTAssertEqual(t.calories, 1532)              // 17.5% below
        XCTAssertEqual(t.protein, 122)                // 1.8 g/kg
        XCTAssertEqual(t.fibre, 21)                   // 14 g per 1000 kcal
        let kcal = 4 * t.protein + 4 * t.carbs + 9 * t.fat
        XCTAssertEqual(Double(kcal), Double(t.calories), accuracy: 6)
    }

    func testSafeFloor() {
        let small = BodyStats(weightKg: 55, heightCm: 160, age: 40, sex: .female)
        let t = Nutrition.targets(small, activity: .sedentary, goal: .fatLoss)
        XCTAssertEqual(t.calories, 1500)
        XCTAssertTrue(t.warnings.contains(.raisedToFloor(floor: 1500)))
        let o = Nutrition.targets(small, activity: .sedentary, goal: .fatLoss, calorieOverride: 1300, allowBelowFloor: true)
        XCTAssertEqual(o.calories, 1300)
        XCTAssertTrue(o.warnings.contains(.belowFloor(floor: 1500)))
        let m = Nutrition.targets(BodyStats(weightKg: 70, heightCm: 170, age: 41, sex: .male), activity: .sedentary, goal: .fatLoss)
        XCTAssertGreaterThanOrEqual(m.calories, 1800)
    }

    func testKetoKeepsProteinAndFlagsIt() {
        let s = BodyStats(weightKg: 90, heightCm: 182, age: 41, sex: .male)
        let keto = MacroPreset.all.first { $0.name == "Keto" }!
        let t = Nutrition.targets(s, activity: .moderate, goal: .maintain, proteinPerKg: 2.0, preset: keto)
        XCTAssertEqual(t.protein, 180)
        XCTAssertTrue(t.warnings.contains(.proteinAbovePreset))
        XCTAssertGreaterThanOrEqual(t.carbs, 0)
    }
}

final class TrainingTests: XCTestCase {
    func testEpley() {
        XCTAssertEqual(Strength.epley(weight: 100, reps: 5), 116.667, accuracy: 0.01)
        XCTAssertEqual(Strength.epley(weight: 100, reps: 1), 100)
        XCTAssertEqual(Strength.epley(weight: 100, reps: 0), 0)
    }

    func testPercentLoadRoundsDown() {
        XCTAssertEqual(Strength.load(percent: 0.825, oneRepMax: 140), 115)   // 115.5 -> 115
        XCTAssertEqual(Strength.load(percent: 0.8, oneRepMax: 100), 80)
    }

    func testAdvisor() {
        let content = try! BundledContent(directory: generated)
        let new3 = ProgramAdvisor.recommend(experience: .new, daysPerWeek: 3, programs: content.programs)
        XCTAssertEqual(new3.first?.programId, "ss-strength-foundations")
        let new2 = ProgramAdvisor.recommend(experience: .new, daysPerWeek: 2, programs: content.programs)
        XCTAssertEqual(new2.first?.programId, "ss-strong-for-life")
        let intermediate2 = ProgramAdvisor.recommend(experience: .intermediate, daysPerWeek: 2, programs: content.programs)
        XCTAssertEqual(intermediate2.first?.programId, "ss-full-body-hypertrophy-2day")
        let adv5 = ProgramAdvisor.recommend(experience: .advanced, daysPerWeek: 5, programs: content.programs)
        XCTAssertEqual(adv5.first?.programId, "ss-muscle-builder-pro")
        XCTAssertFalse(new3.contains { $0.programId.hasPrefix("rw-12") })
    }

    func testLockPolicy() {
        let p = LockPolicy(timeout: 60)
        let t0 = Date(timeIntervalSince1970: 0)
        XCTAssertFalse(p.shouldLock(backgroundedAt: nil, now: t0))
        XCTAssertFalse(p.shouldLock(backgroundedAt: t0, now: t0.addingTimeInterval(59)))
        XCTAssertTrue(p.shouldLock(backgroundedAt: t0, now: t0.addingTimeInterval(60)))
        XCTAssertTrue(LockPolicy(timeout: 0).shouldLock(backgroundedAt: t0, now: t0))
    }

    func testLockWaitsForAWorkoutAndDefaultsToFiveMinutes() {
        let t0 = Date(timeIntervalSince1970: 0)
        let p = LockPolicy(timeout: 300)
        XCTAssertFalse(p.shouldLock(backgroundedAt: t0, now: t0.addingTimeInterval(3600), workoutInProgress: true))
        XCTAssertTrue(p.shouldLock(backgroundedAt: t0, now: t0.addingTimeInterval(300), workoutInProgress: false))
        XCTAssertFalse(p.shouldLock(backgroundedAt: t0, now: t0.addingTimeInterval(299), workoutInProgress: false))
        // A set an hour ago keeps the workout in progress; a session untouched for 3 hours doesn't.
        let now = t0.addingTimeInterval(10 * 3600)
        XCTAssertTrue(LockPolicy.workoutInProgress(lastActivity: [now.addingTimeInterval(-3600)], now: now))
        XCTAssertFalse(LockPolicy.workoutInProgress(lastActivity: [now.addingTimeInterval(-3 * 3600)], now: now))
        XCTAssertFalse(LockPolicy.workoutInProgress(lastActivity: [], now: now))
        // The old 1-minute default moves to 5 minutes; other choices stay.
        XCTAssertEqual(LockPolicy.defaultTimeoutSeconds, 300)
        XCTAssertEqual(LockPolicy.upgradedTimeout(60), 300)
        for kept in [0, 300, 900] { XCTAssertEqual(LockPolicy.upgradedTimeout(kept), kept) }
    }

    func testExtraTrackersStartOffUnlessSomethingWasLogged() {
        XCTAssertFalse(ExtraTrackers.initialSetting(waterEntries: 0, fastingSessions: 0, supplements: 0))
        XCTAssertTrue(ExtraTrackers.initialSetting(waterEntries: 1, fastingSessions: 0, supplements: 0))
        XCTAssertTrue(ExtraTrackers.initialSetting(waterEntries: 0, fastingSessions: 2, supplements: 0))
        XCTAssertTrue(ExtraTrackers.initialSetting(waterEntries: 0, fastingSessions: 0, supplements: 1))
    }
}
