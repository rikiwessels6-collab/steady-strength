import Foundation

public enum Strength {
    /// Epley estimated one-rep max: weight x (1 + reps / 30); a single is itself.
    public static func epley(weight: Double, reps: Int) -> Double {
        guard reps > 0, weight > 0 else { return 0 }
        return reps == 1 ? weight : weight * (1 + Double(reps) / 30)
    }

    /// Load for a %1RM prescription, rounded down to the nearest plate jump.
    public static func load(percent: Double, oneRepMax: Double, increment: Double = 2.5) -> Double {
        let raw = percent * oneRepMax
        guard increment > 0 else { return raw }
        return (raw / increment + 1e-9).rounded(.down) * increment
    }

    /// The lifts a %1RM program needs, with display names.
    public static let oneRepMaxLifts: [(id: String, name: String)] = [
        ("squat", "Squat"), ("bench", "Bench press"), ("deadlift", "Deadlift"), ("ohp", "Overhead press"),
    ]
}

public enum Experience: String, Codable, CaseIterable, Sendable {
    case new, returning, intermediate, advanced

    public var label: String {
        switch self {
        case .new: return "New to lifting"
        case .returning: return "Returning after a break"
        case .intermediate: return "Lifting consistently for 1-3 years"
        case .advanced: return "Lifting for 3+ years"
        }
    }
}

public struct ProgramRecommendation: Equatable, Sendable {
    public let programId: String
    public let reason: String
}

/// Suggests programs; the user always makes the final choice.
public enum ProgramAdvisor {
    public static func recommend(experience: Experience, daysPerWeek: Int, programs: [Program], goal: Goal? = nil) -> [ProgramRecommendation] {
        let ids = Set(programs.map(\.id))
        var out: [ProgramRecommendation] = []
        func add(_ id: String, _ reason: String) {
            if ids.contains(id), !out.contains(where: { $0.programId == id }) { out.append(.init(programId: id, reason: reason)) }
        }
        switch experience {
        case .new, .returning:
            if daysPerWeek <= 2 {
                add("ss-strong-for-life", "Two full-body days, with an optional third, for lasting strength.")
            }
            add("ss-strength-foundations", "The recommended start: three full-body days to learn the main lifts. The first four weeks are an easy on-ramp.")
            add("ss-strong-for-life", "Two full-body days, with an optional third, for lasting strength.")
        case .intermediate:
            if daysPerWeek <= 2 {
                add("ss-full-body-hypertrophy-2day", "Two full-body days with balanced volume for muscle growth.")
            }
            if daysPerWeek <= 3 { add("ss-strength-foundations", "Three full-body sessions with steady, repeatable progression.") }
            if daysPerWeek == 4 {
                add("ss-build-and-grow", "Four days, upper and lower, 12 weeks of steady gains.")
                add("ss-lower-body-focus", "Four days with extra glute and leg work.")
            }
            if daysPerWeek >= 5 {
                add("ss-muscle-builder-pro", "Five days: push, pull, legs, then upper and lower.")
            }
            add("ss-build-and-grow", "Four days, upper and lower, 12 weeks of steady gains.")
            add("ss-strength-foundations", "Three full-body sessions with steady, repeatable progression.")
        case .advanced:
            if daysPerWeek >= 5 {
                add("ss-muscle-builder-pro", "Five days: push, pull, legs, then upper and lower.")
            }
            if daysPerWeek == 4 { add("ss-build-and-grow", "Four days, upper and lower, with enough work for sustained progress.") }
            if daysPerWeek <= 3 { add("ss-strength-foundations", "Three full-body sessions with steady, repeatable progression.") }
            add("ss-muscle-builder-pro", "Five days: push, pull, legs, then upper and lower.")
            add("ss-build-and-grow", "Four days, upper and lower, with enough work for sustained progress.")
        }
        guard let goal else { return out }
        let tag = goal.programTag
        return out.enumerated().sorted { lhs, rhs in
            let leftMatches = programs.first { $0.id == lhs.element.programId }?.goalTags?.contains(tag) == true
            let rightMatches = programs.first { $0.id == rhs.element.programId }?.goalTags?.contains(tag) == true
            return leftMatches == rightMatches ? lhs.offset < rhs.offset : leftMatches
        }.map(\.element)
    }
}

/// When the app locks after being in the background.
public struct LockPolicy: Equatable, Sendable {
    public var timeout: TimeInterval
    public init(timeout: TimeInterval) { self.timeout = timeout }

    public func shouldLock(backgroundedAt: Date?, now: Date) -> Bool {
        guard let b = backgroundedAt else { return false }
        return now.timeIntervalSince(b) >= timeout
    }

    /// The same, but never while a workout is in progress, so the lock can't get in the way between sets.
    public func shouldLock(backgroundedAt: Date?, now: Date, workoutInProgress: Bool) -> Bool {
        !workoutInProgress && shouldLock(backgroundedAt: backgroundedAt, now: now)
    }

    /// What new installs start with: lock after 5 minutes away.
    public static let defaultTimeoutSeconds = 300

    /// The old default was 1 minute. A phone still on it moves up to 5 minutes once; any other choice is kept.
    public static func upgradedTimeout(_ seconds: Int) -> Int { seconds == 60 ? defaultTimeoutSeconds : seconds }

    /// A workout counts as in progress while it is unfinished and it started, or had a set logged, in the last
    /// 3 hours. `lastActivity` holds that latest time for each unfinished workout. An open session left for longer
    /// doesn't keep the app unlocked.
    public static func workoutInProgress(lastActivity: [Date], now: Date, window: TimeInterval = 3 * 3600) -> Bool {
        lastActivity.contains { now.timeIntervalSince($0) < window }
    }

    public static let timeoutChoices: [(seconds: Int, label: String)] = [
        (0, "Immediately"), (60, "After 1 minute"), (300, "After 5 minutes"), (900, "After 15 minutes"),
    ]
}
