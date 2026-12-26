import Foundation

/// One week of the plan every Steady Strength program follows (guide section 4): the week's phase, its note,
/// the target effort in reps in reserve, and whether the lower-fatigue version is offered that week.
public struct WeekRule: Equatable, Sendable {
    public var phase: String?
    public var note: String?
    public var lowFatigueOptional: Bool
    public var rirMin: Double?
    public var rirMax: Double?

    public init(phase: String?, note: String?, lowFatigueOptional: Bool, rirMin: Double?, rirMax: Double?) {
        self.phase = phase; self.note = note; self.lowFatigueOptional = lowFatigueOptional
        self.rirMin = rirMin; self.rirMax = rirMax
    }
}

/// The week-by-week rules the built-in programs use, so programs you build follow the same plan.
/// They are read from a bundled program rather than written out again here: the importer
/// (tools/importer/steady_programs.py, `PHASES`) stays the one place they are defined.
/// Weights still come from `Progression.suggest`, which every program shares.
public enum ProgramRules {
    /// A built-in program that carries the full 12-week plan.
    public static let referenceProgramId = "ss-strength-foundations"

    /// The progression every Steady Strength program describes.
    public static let progressionSummary = "Each week sets the effort, in reps in reserve. Reach the top of the rep range on "
        + "every set at that effort in two sessions in a row and the app suggests the smallest practical increase in weight."

    /// Each week's rule, in order, from one program.
    public static func weekRules(from program: Program) -> [WeekRule] {
        program.weeks.map { week in
            let effort = week.workouts.flatMap(\.slots).first { $0.effort?.type == .rir }?.effort
            return WeekRule(phase: week.phase, note: week.phaseNote, lowFatigueOptional: week.lowFatigueOptional ?? false,
                            rirMin: effort?.min, rirMax: effort?.max)
        }
    }

    /// The shared weekly plan, taken from the reference program (or any 12-week Steady Strength program).
    /// Empty when neither is loaded.
    public static func weekRules(in programs: [Program]) -> [WeekRule] {
        let reference = programs.first { $0.id == referenceProgramId }
            ?? programs.first { $0.family == "steady-strength" && $0.weeks.count >= 12 }
        return reference.map(weekRules(from:)) ?? []
    }

    /// The rule for week `number` (1-based). Programs longer than the plan start it again from week 1.
    public static func rule(forWeek number: Int, in rules: [WeekRule]) -> WeekRule? {
        guard !rules.isEmpty, number >= 1 else { return nil }
        return rules[(number - 1) % rules.count]
    }
}
