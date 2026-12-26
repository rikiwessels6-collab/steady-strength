import Foundation

/// "Last time" for an exercise: the previous session's sets in one short line.
public enum LastTime {
    /// "60 kg × 8, 8, 7 · 65 kg × 5". Bodyweight sets (no load) read "10, 10, 8 reps".
    public static func summary(_ sets: [LoggedSet]) -> String {
        var groups: [(weight: Double, reps: [Int])] = []
        for s in sets {
            if let last = groups.last, last.weight == s.weight {
                groups[groups.count - 1].reps.append(s.reps)
            } else {
                groups.append((s.weight, [s.reps]))
            }
        }
        guard !groups.isEmpty else { return "" }
        if groups.count == 1 && groups[0].weight == 0 {
            return groups[0].reps.map(String.init).joined(separator: ", ") + " reps"
        }
        return groups.map { g in
            (g.weight == 0 ? "" : "\(NumberText.format(g.weight)) kg × ") + g.reps.map(String.init).joined(separator: ", ")
        }
        .joined(separator: " · ")
    }
}

/// Everything the weekly summary reads, already reduced to numbers. Training, cardio and weight only: food logging was removed (Dec 2026).
public struct WeekFacts: Equatable, Sendable {
    public var sessions = 0
    public var plannedSessions = 0
    public var sets = 0
    public var volumeKg = 0.0
    public var records: [String] = []
    /// Cardio logged in the app this week.
    public var cardioMinutes = 0
    public var cardioSessions = 0
    public var goal: Goal?
    /// Average check-in weight this week and the week before.
    public var weightThisWeek: Double?
    public var weightPrevious: Double?
    public init() {}
}

public enum WeekSummary {
    public static func headline(_ f: WeekFacts) -> String {
        if f.plannedSessions == 0 { return f.sessions == 1 ? "1 session this week" : "\(f.sessions) sessions this week" }
        if f.sessions >= f.plannedSessions { return "All \(f.plannedSessions) sessions done" }
        if f.sessions == 0 { return "A rest week" }
        return "\(f.sessions) of \(f.plannedSessions) sessions"
    }

    /// Plain observations, in the order worth reading. Suggestions, never instructions or medical advice.
    public static func notes(_ f: WeekFacts) -> [String] {
        var out: [String] = []

        if f.sessions == 0 {
            out.append("No sessions logged. A Minimum session still keeps the habit going.")
        } else if f.plannedSessions > 0 && f.sessions < f.plannedSessions {
            out.append("You trained \(f.sessions) of \(f.plannedSessions) planned days. If the week was busy, a shorter version keeps progress moving.")
        } else if f.plannedSessions > 0 {
            out.append("Every planned session done. That consistency is what drives progress.")
        }

        if f.cardioSessions > 0 {
            out.append("Cardio: \(f.cardioMinutes) min across \(f.cardioSessions) session\(f.cardioSessions == 1 ? "" : "s").")
        }

        if !f.records.isEmpty {
            out.append("New best on " + f.records.joined(separator: ", ") + ".")
        }

        if let now = f.weightThisWeek, let before = f.weightPrevious {
            let change = now - before
            let size = String(format: "%.1f", abs(change))
            var line = abs(change) < 0.15 ? "Weight is steady at about \(String(format: "%.1f", now)) kg."
                : "Weight averaged \(String(format: "%.1f", now)) kg, \(change < 0 ? "down" : "up") \(size) kg on the week before."
            switch f.goal {
            case .fatLoss?:
                if change <= -0.15 { line += " That's the direction you're aiming for." }
                else if change >= 0.15 { line += " One week is noisy; look at two or three weeks before reading much into it." }
            case .buildMuscle?:
                if change >= 0.15 { line += " That fits building." }
                else if change <= -0.15 { line += " If it keeps falling for a couple of weeks, you may need a little more food." }
            default: break
            }
            out.append(line)
        } else if f.weightThisWeek == nil {
            out.append("No weight logged this week. A check-in gives next week's summary a trend to read.")
        }

        return out
    }
}
