import Foundation
import SwiftData
import SteadyCore

/// One-off settings changes, run when the app opens and after a restore. They only touch settings, never
/// anything you logged.
enum SettingsUpkeep {
    @MainActor
    static func run(_ context: ModelContext) {
        guard let s = try? context.fetch(FetchDescriptor<AppSettings>()).first else { return }
        var changed = false
        if s.showExtraTrackers == nil {
            // Left undecided if the store can't be read, so a tracker with entries is never hidden by mistake.
            if let water = try? context.fetchCount(FetchDescriptor<WaterEntry>()),
               let fasting = try? context.fetchCount(FetchDescriptor<FastingSession>()),
               let supplements = try? context.fetchCount(FetchDescriptor<SupplementEntry>()) {
                s.showExtraTrackers = ExtraTrackers.initialSetting(waterEntries: water, fastingSessions: fasting,
                                                                   supplements: supplements)
                changed = true
            }
        }
        if !s.lockTimeoutUpgraded {
            s.lockTimeoutSeconds = LockPolicy.upgradedTimeout(s.lockTimeoutSeconds)
            s.lockTimeoutUpgraded = true
            changed = true
        }
        if changed { try? context.save() }
    }
}
