import Foundation

/// Programs that used to ship and were taken out. A saved plan that still points at one is moved to the
/// closest current program; finished sessions keep their program id, name and sets, so history is untouched.
public enum RetiredPrograms {
    /// The four Beginner 12-Week Strength options (retired Dec 2026) and what replaces each.
    public static let replacements: [String: String] = [
        "beginner-12wk-option-a": "ss-strength-foundations",   // 2 days
        "beginner-12wk-option-b": "ss-strength-foundations",   // 3 days
        "beginner-12wk-option-c": "ss-build-and-grow",         // 4 days, upper/lower
        "beginner-12wk-option-d": "ss-build-and-grow",         // 5 days
    ]

    /// The current program to move a saved plan to, or nil if the plan's program still exists
    /// (or is one the person built, which never retires).
    public static func replacement(for programId: String, in content: BundledContent) -> Program? {
        guard content.program(programId) == nil, let id = replacements[programId] else { return nil }
        return content.program(id)
    }
}
