import Foundation

/// Copies of your data that the app keeps inside itself on this phone, so a restore or an update that goes
/// wrong can be undone. A daily copy is made when you open the app, and another just before every restore.
/// These name, date and prune the files; the app writes them.
public enum SafetyCopyPlan {
    public enum Reason: String, CaseIterable, Sendable {
        case daily
        case beforeRestore = "before-restore"
    }

    /// How many copies of each kind to keep.
    public static let keep = 3
    public static let prefix = "safety-"

    /// "safety-daily-20261125-071502.json". Names of one kind sort by time.
    public static func fileName(_ reason: Reason, at date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let stamp = String(format: "%04d%02d%02d-%02d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0,
                           c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        return prefix + reason.rawValue + "-" + stamp + ".json"
    }

    /// The kind and time of one of these files, or nil for anything else.
    public static func parse(_ name: String, calendar: Calendar = .current) -> (reason: Reason, date: Date)? {
        guard name.hasPrefix(prefix), name.hasSuffix(".json") else { return nil }
        let body = name.dropFirst(prefix.count).dropLast(".json".count)
        for reason in Reason.allCases {
            let lead = reason.rawValue + "-"
            guard body.hasPrefix(lead) else { continue }
            let stamp = body.dropFirst(lead.count)
            let digits = stamp.replacingOccurrences(of: "-", with: "")
            guard stamp.count == 15, digits.count == 14, digits.allSatisfy(\.isNumber) else { return nil }
            func n(_ from: Int, _ len: Int) -> Int {
                let s = digits.index(digits.startIndex, offsetBy: from)
                return Int(digits[s..<digits.index(s, offsetBy: len)]) ?? 0
            }
            var c = DateComponents()
            c.year = n(0, 4); c.month = n(4, 2); c.day = n(6, 2); c.hour = n(8, 2); c.minute = n(10, 2); c.second = n(12, 2)
            guard let date = calendar.date(from: c) else { return nil }
            return (reason, date)
        }
        return nil
    }

    /// Copies of each kind beyond the newest `keep`. Any other file is left alone.
    public static func toRemove(_ names: [String], keep: Int = keep) -> [String] {
        var out: [String] = []
        for reason in Reason.allCases {
            let ours = names.filter { parse($0)?.reason == reason }.sorted(by: >)
            out += ours.dropFirst(max(keep, 1))
        }
        return out
    }

    /// A daily copy is due when there is none from today yet.
    public static func dailyIsDue(last: Date?, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let last else { return true }
        return !calendar.isDate(last, inSameDayAs: now)
    }
}
