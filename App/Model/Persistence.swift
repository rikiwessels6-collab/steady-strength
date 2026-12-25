import Foundation
import SwiftData

enum Persistence {
    /// Every stored model. Adding one means updating `eraseAll`, `DataExport.Snapshot` and `DataImport.apply`
    /// too; `FeatureTests.testEveryStoredFieldIsInTheBackupOrDeliberatelyLeftOut` fails until you do.
    static let models: [any PersistentModel.Type] = [
        UserProfile.self, TrainingPlan.self, NutritionPlan.self, CheckInSettings.self, AppSettings.self,
        WorkoutLog.self, SetLog.self, FoodEntry.self, MealDraftRecord.self, SavedFood.self, CheckInEntry.self, ExerciseNote.self,
        ProgressPhoto.self, CustomExercise.self, SavedMeal.self, Recipe.self, CustomProgram.self, WaterEntry.self,
        CardioSession.self, FastingSession.self, SupplementEntry.self,
    ]
    static let schema = Schema(models)

    /// UI tests pass -UITestInMemory to start from a clean, throwaway store.
    static var isUITest: Bool { ProcessInfo.processInfo.arguments.contains("-UITestInMemory") }

    /// The one store for the app and its Siri shortcuts.
    static var shared: ModelContainer { opened.container }

    /// Why the saved data couldn't be opened, if it couldn't. The app then shows `StoreRecoveryView` (share your
    /// data, start fresh from a copy) instead of crashing on every launch. Nothing is deleted.
    static var openProblem: String? { opened.problem }

    private static let opened: (container: ModelContainer, problem: String?) = openForApp()

    private static func openForApp() -> (container: ModelContainer, problem: String?) {
        if isUITest {
            // -UITestStoreFailure shows the recovery screen, as if an update couldn't open the data.
            let problem = ProcessInfo.processInfo.arguments.contains("-UITestStoreFailure") ? "Simulated for a test." : nil
            return (inMemory(), problem)
        }
        do {
            switch open(at: try storeURL()) {
            case .success(let container): return (container, nil)
            case .failure(let error): return (inMemory(), String(describing: error))
            }
        } catch {
            return (inMemory(), String(describing: error))
        }
    }

    /// Where the saved data lives.
    static func storeURL() throws -> URL {
        try storeDirectory().appendingPathComponent("SteadyStrength.store")
    }

    /// Opens (and if needed upgrades) the store at `url`. A failure is returned, never a crash, and the files are left as they are.
    static func open(at url: URL) -> Result<ModelContainer, Error> {
        do {
            return .success(try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url)))
        } catch {
            return .failure(error)
        }
    }

    /// An empty store in memory, so the recovery screen has something to run on.
    static func inMemory() -> ModelContainer {
        do {
            return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        } catch {
            fatalError("Could not create an empty in-memory store: \(error)")
        }
    }

    /// The database file and the two files SQLite keeps beside it.
    static func storeFiles(_ url: URL) -> [URL] {
        [url, URL(fileURLWithPath: url.path + "-wal"), URL(fileURLWithPath: url.path + "-shm")]
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Application Support/StoreRecovery: store files that couldn't be opened are moved here, never deleted.
    static func recoveryDirectory() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return base.appendingPathComponent("StoreRecovery", isDirectory: true)
    }

    /// Recovery: moves the store that couldn't be opened into its own dated folder under `recoveryRoot`, opens a new
    /// empty store in its place and restores `snapshot` into it. If the new store can't be made, the old files are
    /// moved back. Returns the folder holding the old files.
    @MainActor
    @discardableResult
    static func startFresh(storeURL url: URL, recoveryRoot: URL, restoring snapshot: DataExport.Snapshot) throws -> URL {
        let fm = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: .now).replacingOccurrences(of: ":", with: "-")
        let folder = recoveryRoot.appendingPathComponent("Store-\(stamp)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true,
                               attributes: [.protectionKey: FileProtectionType.completeUnlessOpen])
        var moved: [(from: URL, to: URL)] = []
        var movedAll = false
        do {
            for file in storeFiles(url) {
                let dest = folder.appendingPathComponent(file.lastPathComponent)
                try fm.moveItem(at: file, to: dest)
                moved.append((file, dest))
            }
            movedAll = true
            let fresh = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            _ = try DataImport.apply(snapshot, into: fresh.mainContext)
            return folder
        } catch {
            // Once every old file is safely moved, anything at `url` is the new store; remove it so the old files can go back.
            if movedAll { for file in storeFiles(url) { try? fm.removeItem(at: file) } }
            for m in moved.reversed() { try? fm.moveItem(at: m.to, to: m.from) }
            throw error
        }
    }

    /// Application Support/Store, encrypted by iOS whenever the phone is locked
    /// (complete-unless-open protection: an in-progress save can finish if the phone locks).
    static func storeDirectory() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let dir = base.appendingPathComponent("Store", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.completeUnlessOpen])
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: dir.path)
        return dir
    }

    /// Deletes every record. Used by "Erase all my data".
    @MainActor
    static func eraseAll(_ context: ModelContext) throws {
        try context.delete(model: UserProfile.self)
        try context.delete(model: TrainingPlan.self)
        try context.delete(model: NutritionPlan.self)
        try context.delete(model: CheckInSettings.self)
        try context.delete(model: FoodEntry.self)
        try context.delete(model: MealDraftRecord.self)
        try context.delete(model: SavedFood.self)
        try context.delete(model: CheckInEntry.self)
        try context.delete(model: ExerciseNote.self)
        try context.delete(model: ProgressPhoto.self)
        try context.delete(model: CustomExercise.self)
        try context.delete(model: SavedMeal.self)
        try context.delete(model: Recipe.self)
        try context.delete(model: CustomProgram.self)
        try context.delete(model: WaterEntry.self)
        try context.delete(model: CardioSession.self)
        try context.delete(model: FastingSession.self)
        try context.delete(model: SupplementEntry.self)
        PhotoStore.deleteAll()
        SafetyCopies.deleteAll()
        // Deleted one by one: a batch delete is refused because every set must belong to a workout.
        for log in try context.fetch(FetchDescriptor<WorkoutLog>()) { context.delete(log) }
        for set in try context.fetch(FetchDescriptor<SetLog>()) { context.delete(set) }
        try context.delete(model: AppSettings.self)
        try context.save()
    }
}
