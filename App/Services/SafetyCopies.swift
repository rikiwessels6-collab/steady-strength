import Foundation
import SwiftData
import SteadyCore

/// Copies of your data kept inside the app on this phone (Application Support/SafetyCopies), locked whenever
/// the phone is locked. One is made each day you open the app, and one just before every restore, so a restore
/// or an update that goes wrong can be undone. The newest 3 of each kind are kept. Progress photos are separate
/// files that a restore never removes, so only their list is in these copies.
enum SafetyCopies {
    struct Copy: Equatable {
        let url: URL
        let reason: SafetyCopyPlan.Reason
        let date: Date
    }

    enum CopyError: LocalizedError {
        case couldNotSave(String)
        var errorDescription: String? {
            switch self {
            case .couldNotSave(let why):
                return "A copy of what's on this phone couldn't be saved first, so nothing was restored. \(why)"
            }
        }
    }

    /// Tests point this at a temporary folder.
    static var directoryOverride: URL?

    static func directory() throws -> URL {
        if let directoryOverride {
            try FileManager.default.createDirectory(at: directoryOverride, withIntermediateDirectories: true)
            return directoryOverride
        }
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let dir = base.appendingPathComponent("SafetyCopies", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.completeUnlessOpen])
        return dir
    }

    /// All copies on this phone, newest first.
    static func list() -> [Copy] {
        guard let dir = try? directory(),
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return [] }
        return names.compactMap { name in
            SafetyCopyPlan.parse(name).map { Copy(url: dir.appendingPathComponent(name), reason: $0.reason, date: $0.date) }
        }
        .sorted { $0.date > $1.date }
    }

    static func latest(_ reason: SafetyCopyPlan.Reason? = nil) -> Copy? {
        list().first { reason == nil || $0.reason == reason }
    }

    /// Saves a copy of everything in the store. Returns nil when there is nothing to keep yet (no profile).
    @MainActor
    @discardableResult
    static func save(_ context: ModelContext, reason: SafetyCopyPlan.Reason, now: Date = .now) throws -> Copy? {
        guard try context.fetchCount(FetchDescriptor<UserProfile>()) > 0 else { return nil }
        let data = try DataExport.encoded(context, includePhotos: false)
        let dir = try directory()
        var name = SafetyCopyPlan.fileName(reason, at: now)
        var url = dir.appendingPathComponent(name)
        var bump = now
        while FileManager.default.fileExists(atPath: url.path) {   // two in the same second
            bump = bump.addingTimeInterval(1)
            name = SafetyCopyPlan.fileName(reason, at: bump)
            url = dir.appendingPathComponent(name)
        }
        try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        prune(dir)
        return Copy(url: url, reason: reason, date: bump)
    }

    /// The daily copy, once a day when the app opens. Failures are quiet: the next open tries again.
    @MainActor
    static func saveDailyIfDue(_ context: ModelContext) {
        guard SafetyCopyPlan.dailyIsDue(last: latest(.daily)?.date) else { return }
        _ = try? save(context, reason: .daily)
    }

    /// Removes every safety copy. Used by "Erase all my data".
    static func deleteAll() {
        guard let dir = try? directory() else { return }
        try? FileManager.default.removeItem(at: dir)
    }

    private static func prune(_ dir: URL) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
        for name in SafetyCopyPlan.toRemove(names) {
            try? fm.removeItem(at: dir.appendingPathComponent(name))
        }
    }
}
