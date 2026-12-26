import Foundation

/// Fasting, supplements, daily habits and water sit behind one Settings switch, "Extra trackers".
/// Hiding them never deletes anything: entries stay on the phone and in backups.
public enum ExtraTrackers {
    /// The switch's first value on a phone. A new install starts with it off. A phone that already has water,
    /// fasting or supplement entries starts with it on, so nobody's tracker disappears after an update.
    public static func initialSetting(waterEntries: Int, fastingSessions: Int, supplements: Int) -> Bool {
        waterEntries > 0 || fastingSessions > 0 || supplements > 0
    }
}
