import Foundation

/// A completed set as logged.
public struct LoggedSet: Sendable, Equatable {
    public var weight: Double
    public var reps: Int
    public var rpe: Double?
    public init(weight: Double, reps: Int, rpe: Double? = nil) {
        self.weight = weight; self.reps = reps; self.rpe = rpe
    }
}

/// One past session of a single exercise.
public struct ExerciseHistory: Sendable, Equatable {
    public var date: Date
    public var sets: [LoggedSet]
    public var targetSets: Int
    public var targetTop: [Int?]       // per set
    public var targetMin: [Int?]       // per set
    /// The prescribed effort ceiling on the RPE scale, if known. RPE programs store their top RPE; programs
    /// written in reps in reserve store 10 minus the fewest reps in reserve (1-2 RIR is RPE 9).
    public var maxRPE: Double?
    /// An easier session: an easy (deload) week, the Low energy version, or a lowered load. It never moves
    /// the weight up or down, and it neither counts towards nor breaks a run of good sessions.
    public var light: Bool
    public init(date: Date, sets: [LoggedSet], targetSets: Int, targetTop: [Int?], targetMin: [Int?], maxRPE: Double?,
                light: Bool = false) {
        self.date = date; self.sets = sets; self.targetSets = targetSets
        self.targetTop = targetTop; self.targetMin = targetMin; self.maxRPE = maxRPE; self.light = light
    }

    /// The weight every completed set was done at (the lightest one).
    public var workingWeight: Double? { sets.map(\.weight).min() }

    /// Any set felt harder than the prescribed ceiling.
    public var wasTooHard: Bool { sets.contains { ($0.rpe ?? 0) > (maxRPE ?? 10) + 0.5 } }

    /// The effort tap said it was clearly easy: the last set was rated, and every rated set was at least
    /// two points under the ceiling (RPE 7 or easier when the ceiling is RPE 9 or unknown).
    public var feltEasy: Bool {
        guard let lastRated = sets.last?.rpe else { return false }
        let easy = min(maxRPE ?? 9, 9) - 2
        return lastRated <= easy && sets.allSatisfy { ($0.rpe ?? 0) <= easy }
    }

    /// Every set's target here was at least today's target, so a good session here supports an increase today.
    /// False when today's plan asks for more reps (for example 3 x 6 last week, 3 x 8 this week).
    public func targetsCover(_ today: PlannedExercise) -> Bool {
        guard !targetTop.isEmpty else { return true }
        for i in 0..<max(today.sets, 1) {
            guard let now = today.targetReps(set: i) else { continue }
            let then = i < targetTop.count ? targetTop[i] : targetTop.last ?? nil
            if let then, then < now { return false }
        }
        return true
    }

    /// `short`: fewer sets than planned, but every set done reached its minimum reps. A short session
    /// is not a missed one: the weight holds and it never counts towards a deload.
    public enum Outcome: Equatable, Sendable { case hitTop, inRange, short, missed }

    public var outcome: Outcome {
        guard sets.count >= targetSets else {
            for (i, s) in sets.enumerated() {
                let lo = i < targetMin.count ? targetMin[i] : targetMin.last ?? nil
                if let lo, s.reps < lo { return .missed }
            }
            return .short
        }
        let tooHard = wasTooHard
        var top = true, inRange = true
        for (i, s) in sets.enumerated() {
            let hi = i < targetTop.count ? targetTop[i] : targetTop.last ?? nil
            let lo = i < targetMin.count ? targetMin[i] : targetMin.last ?? nil
            if let hi, s.reps < hi { top = false }
            if let lo, s.reps < lo { inRange = false }
        }
        if top && !tooHard { return .hitTop }
        return inRange ? .inRange : .missed
    }
}

/// Why the engine suggested what it did. Weekly increases are never forced.
public enum ReasonCode: String, Codable, Sendable, CaseIterable {
    case topOfRangeAtRir = "TOP_OF_RANGE_AT_RIR"          // suggest the smallest increase
    case belowRepMin = "BELOW_REP_MIN"                    // hold
    case rirTooLow = "RIR_TOO_LOW"                        // hold, ease off
    case dropTwoExposures = "DROP_TWO_EXPOSURES"          // hold or reduce, review recovery
    case newExerciseBaseline = "NEW_EXERCISE_BASELINE"
    case techniqueFlag = "TECHNIQUE_FLAG"
    case discomfortFlag = "DISCOMFORT_FLAG"
    case readinessLow = "READINESS_LOW"
    case missedReturnReduction = "MISSED_RETURN_REDUCTION"
    case userDeclined = "USER_DECLINED"
}

public struct LoadSuggestion: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case byFeel, percent, increase, hold, retry, deload }
    public var weight: Double?
    public var kind: Kind
    public var reason: String
    public var code: ReasonCode? = nil
    /// The weight used last time, so the app can offer "keep" next to "use the suggestion".
    public var previousWeight: Double? = nil

    /// Increases and deloads change the weight, so the user confirms them; holds and first-time picks don't need to.
    public var needsConfirmation: Bool { kind == .increase || kind == .deload }
}

/// The weight steps the app suggests after a good session, from Settings.
/// - lower: squats and deadlifts (main lifts only), 5 kg by default.
/// - upper: other main and compound lifts (presses, rows, pulldowns, goblet squats...), 2.5 kg.
/// - small: accessories and isolation work (lateral raises, curls, face pulls, rotator-cuff work...), 1 kg.
/// One rule for program sessions, programs you build and open workouts.
public struct WeightSteps: Equatable, Sendable {
    public var upper: Double
    public var lower: Double
    public var small: Double

    public init(upper: Double = 2.5, lower: Double = 5, small: Double = 1) {
        self.upper = upper; self.lower = lower; self.small = small
    }

    public static let standard = WeightSteps()

    static let lowerPatterns: Set<String> = ["squat", "hinge"]

    public func step(for exercise: Exercise?) -> Double {
        guard let e = exercise else { return upper }
        if e.tier == "main" && Self.lowerPatterns.contains(e.pattern) { return lower }
        let customBarbell = e.isCustom && e.equipment.contains("barbell")
        if e.tier == "accessory" && !customBarbell { return min(small, upper) }
        return upper
    }
}

/// Progressive overload on top of the program. It only suggests: the program
/// and the user's own choice of weight always win.
public enum Progression {
    /// How much to add after a good session. Same rule for every program and open workouts.
    public static func increment(for exercise: Exercise?, steps: WeightSteps = .standard) -> Double {
        steps.step(for: exercise)
    }

    public static func roundDown(_ w: Double, to step: Double) -> Double {
        guard step > 0 else { return w }
        return ((w / step) + 1e-9).rounded(.down) * step
    }

    /// How many good sessions in a row, at the same weight, it takes before the app suggests more weight.
    /// The owner's program notes: wait for two good sessions in a row before adding load.
    public static let goodSessionsBeforeIncrease = 2

    /// Suggested working weight for today.
    /// - history: this exercise's past sessions, oldest first.
    /// - lightToday: today is an easier session (an easy week, the Low energy version or a lowered load), so the weight holds.
    ///
    /// Weight goes up only when every set reached the top of its range, at or under the planned effort, in two
    /// sessions in a row at the same weight, and today's reps are no higher than in those sessions. An effort
    /// tap that says it was clearly easy allows the increase after one session; one that says it was too hard
    /// holds. Easier sessions never move the weight and are looked past.
    public static func suggest(for planned: PlannedExercise, exercise: Exercise?, history: [ExerciseHistory],
                               oneRepMaxes: [String: Double], increment step: Double? = nil,
                               lightToday: Bool = false) -> LoadSuggestion {
        let inc = step ?? increment(for: exercise)
        if let pct = planned.pct1RM, let lift = planned.pctLift, let orm = oneRepMaxes[lift],
           planned.exerciseId == planned.originalExerciseId {
            let w = Strength.load(percent: pct, oneRepMax: orm, increment: 2.5)
            return .init(weight: w, kind: .percent, reason: "\(Int((pct * 100).rounded()))% of your \(lift) 1RM")
        }
        let usable = history.filter { $0.workingWeight != nil }
        // Easier sessions never move the weight, so decide from the normal sessions around them.
        let normal = usable.filter { !$0.light }
        let sessions = normal.isEmpty ? usable : normal
        guard let last = sessions.last, let w = last.workingWeight else {
            let effort = planned.effortText.map { " at \($0)" } ?? ""
            return .init(weight: nil, kind: .byFeel, reason: "First time: pick a weight you can do for \(planned.repsText)\(effort).",
                         code: .newExerciseBaseline)
        }
        if lightToday {
            return .init(weight: w, kind: .hold, reason: "Easier session today. Same weight as last time.", previousWeight: w)
        }
        switch last.outcome {
        case .hitTop:
            if !last.targetsCover(planned) {
                return .init(weight: w, kind: .hold, reason: "More reps today than last time. Same weight while you build up to them.",
                             previousWeight: w)
            }
            if last.feltEasy && !last.light {
                return .init(weight: w + inc, kind: .increase, reason: "You hit every rep and it felt easy. Add \(NumberText.format(inc)) kg.",
                             code: .topOfRangeAtRir, previousWeight: w)
            }
            let run = sessions.reversed().prefix(while: { s in
                !s.light && s.outcome == .hitTop && abs((s.workingWeight ?? -1) - w) < 0.01 && s.targetsCover(planned)
            }).count
            if run >= goodSessionsBeforeIncrease {
                return .init(weight: w + inc, kind: .increase, reason: "You hit every rep two sessions in a row. Add \(NumberText.format(inc)) kg.",
                             code: .topOfRangeAtRir, previousWeight: w)
            }
            return .init(weight: w, kind: .hold, reason: "You hit every rep last time. Do it once more at this weight, then add \(NumberText.format(inc)) kg.",
                         previousWeight: w)
        case .short:
            return .init(weight: w, kind: .hold, reason: "You did fewer sets than planned last time. Same weight.",
                         previousWeight: w)
        case .inRange:
            if last.wasTooHard {
                return .init(weight: w, kind: .hold, reason: "That felt harder than planned. Same weight; ease off a little.",
                             code: .rirTooLow, previousWeight: w)
            }
            return .init(weight: w, kind: .hold, reason: "Same weight; aim for more reps.", previousWeight: w)
        case .missed:
            if sessions.count >= 2, let prev = sessions.dropLast().last, prev.outcome == .missed, prev.workingWeight == w {
                let d = max(0, roundDown(w * 0.9, to: inc))
                return .init(weight: d, kind: .deload, reason: "Missed twice in a row. Drop about 10% and build back up; check sleep, food and technique.",
                             code: .dropTwoExposures, previousWeight: w)
            }
            return .init(weight: w, kind: .retry, reason: "Missed reps last time. Same weight again.", code: .belowRepMin, previousWeight: w)
        }
    }

    /// Which of a past session's slots to compare with today's slot when an exercise appears more than once
    /// in a session (a heavy top set then back-off sets), so each keeps its own weight.
    /// - groups: that session's sets of this exercise, one group per slot, in slot order.
    /// - occurrence: today's slot is number `index` (from 0) of `count` slots with this exercise.
    /// With one slot today, all of that session's sets are used, as before.
    public static func slotSets<T>(_ groups: [[T]], index: Int, count: Int) -> [T] {
        guard count > 1 else { return groups.flatMap { $0 } }
        return groups.indices.contains(index) ? groups[index] : []
    }

    /// Warm-up ramp before a main lift (12-week pyramid: bar x15, 40%, 60%, 70-75%).
    public static func warmupSets(working: Double, barWeight: Double = 20) -> [LoggedSet] {
        guard working > barWeight else { return [] }
        let steps: [(Double, Int)] = [(0.4, 5), (0.6, 3), (0.725, 2)]
        var out = [LoggedSet(weight: barWeight, reps: 15)]
        for (p, r) in steps {
            let w = max(barWeight, roundDown(working * p, to: 2.5))
            if w > (out.last?.weight ?? 0) { out.append(LoggedSet(weight: w, reps: r)) }
        }
        return out
    }
}
