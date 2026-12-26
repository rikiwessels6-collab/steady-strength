import Foundation
import SwiftData
import SteadyCore

/// "Restore from a backup": reads a file made by Export my data and rebuilds your profile, plans, workouts,
/// food, check-ins, fasting, supplements and notes on this phone. Before anything is replaced, a safety copy
/// of what's on the phone is saved (see SafetyCopies), so a restore can be undone.
/// Progress photos are added, never removed: photos already on this phone stay, and photos in the file
/// (build 37 onwards) that aren't on the phone yet are added.
enum DataImport {
    enum ImportError: LocalizedError {
        case notABackup
        var errorDescription: String? { "That file isn't a Steady Strength backup." }
    }

    struct Summary: Equatable {
        var workouts = 0, foodEntries = 0, checkIns = 0, photos = 0
        /// True when a copy of what was on the phone was saved first.
        var keptACopy = false
        var text: String {
            var t = "Restored \(workouts) workouts, \(foodEntries) food entries and \(checkIns) check-ins"
            t += photos > 0 ? ", and added \(photos) progress photos." : "."
            if keptACopy { t += " What was on this phone before is kept as a safety copy: Settings > Undo last restore brings it back." }
            return t
        }
    }

    static func decode(_ data: Data) throws -> DataExport.Snapshot {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let snap = try? d.decode(DataExport.Snapshot.self, from: data), snap.app == "Steady Strength",
              snap.profile != nil else { throw ImportError.notABackup }
        return snap
    }

    @MainActor
    static func restore(from url: URL, into context: ModelContext) throws -> Summary {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let snap = try decode(try Data(contentsOf: url))
        return try restore(snap, into: context)
    }

    /// Saves a safety copy of what's on the phone, then replaces it with the backup. If the copy can't be
    /// saved, nothing is changed.
    @MainActor
    static func restore(_ snap: DataExport.Snapshot, into context: ModelContext) throws -> Summary {
        let copy: SafetyCopies.Copy?
        do { copy = try SafetyCopies.save(context, reason: .beforeRestore) }
        catch { throw SafetyCopies.CopyError.couldNotSave(error.localizedDescription) }
        do {
            var summary = try apply(snap, into: context)
            summary.keptACopy = copy != nil
            return summary
        } catch {
            context.rollback()
            throw error
        }
    }

    @MainActor
    static func apply(_ snap: DataExport.Snapshot, into context: ModelContext) throws -> Summary {
        // Replace everything except settings and photos.
        try context.delete(model: UserProfile.self)
        try context.delete(model: TrainingPlan.self)
        try context.delete(model: NutritionPlan.self)
        try context.delete(model: CheckInSettings.self)
        try context.delete(model: FoodEntry.self)
        try context.delete(model: SavedFood.self)
        try context.delete(model: CheckInEntry.self)
        try context.delete(model: ExerciseNote.self)
        try context.delete(model: CustomExercise.self)
        try context.delete(model: SavedMeal.self)
        try context.delete(model: Recipe.self)
        try context.delete(model: CustomProgram.self)
        try context.delete(model: WaterEntry.self)
        try context.delete(model: CardioSession.self)
        try context.delete(model: FastingSession.self)
        try context.delete(model: SupplementEntry.self)
        // Deleted one by one: a batch delete is refused because every set must belong to a workout.
        for log in try context.fetch(FetchDescriptor<WorkoutLog>()) { context.delete(log) }
        for set in try context.fetch(FetchDescriptor<SetLog>()) { context.delete(set) }

        var summary = Summary()
        if let p = snap.profile {
            let profile = UserProfile(name: p.name, birthYear: p.birthYear, sex: Sex(rawValue: p.sex) ?? .female,
                                      heightCm: p.heightCm, weightKg: p.weightKg, bodyFatRange: p.bodyFatRange,
                                      goal: Goal(rawValue: p.goal) ?? .generalHealth,
                                      experience: Experience(rawValue: p.experience) ?? .new,
                                      activity: ActivityLevel(rawValue: p.activity) ?? .light,
                                      injuries: p.injuries, perimenopause: p.perimenopause)
            profile.goalChangedAt = p.goalChangedAt
            if let d = p.createdAt { profile.createdAt = d }
            context.insert(profile)
        }
        if let t = snap.trainingPlan {
            let plan = TrainingPlan(programId: t.programId, startDate: t.startDate, daysPerWeek: t.daysPerWeek,
                                    preferredWeekdays: t.preferredWeekdays, sessionMinutes: t.sessionMinutes,
                                    fixedCommitments: t.fixedCommitments,
                                    avoidHeavyLegsNextToCommitments: t.avoidHeavyLegsNextToCommitments ?? false,
                                    equipmentProfileId: t.equipmentProfileId, equipment: t.equipment, oneRepMaxes: t.oneRepMaxes)
            plan.nextSessionIndex = t.nextSessionIndex
            if let u = t.upperIncrement { plan.upperIncrement = u }
            if let l = t.lowerIncrement { plan.lowerIncrement = l }
            if let sm = t.smallIncrement { plan.smallIncrement = sm }
            context.insert(plan)
        }
        if let n = snap.nutritionPlan {
            let plan = NutritionPlan(calories: n.calories, protein: n.protein, carbs: n.carbs, fat: n.fat, fibre: n.fibre,
                                     maintenance: n.maintenance, presetName: n.presetName, proteinPerKg: n.proteinPerKg,
                                     startAtMaintenance: n.startAtMaintenance)
            plan.easeInUntil = n.easeInUntil
            plan.lastCoachAdjustAt = n.lastCoachAdjustAt
            if let d = n.createdAt { plan.createdAt = d }
            context.insert(plan)
        }
        if let c = snap.checkInSettings {
            let settings = CheckInSettings(weekday: c.weekday, sleepGoalHours: c.sleepGoalHours, stepsGoal: c.stepsGoal,
                                           metrics: c.metrics, dailyCheckIns: c.dailyCheckIns)
            if let w = c.waterGoalMl { settings.waterGoalMl = w }
            context.insert(settings)
        }
        for r in snap.customExercises ?? [] {
            let e = CustomExercise(name: r.name, primaryMuscle: r.primaryMuscle, secondaryMuscle: r.secondaryMuscle, kind: r.kind,
                                   loadable: r.loadable, unilateral: r.unilateral, timed: r.timed)
            e.exerciseId = r.exerciseId
            if let d = r.createdAt { e.createdAt = d }
            context.insert(e)
        }
        for r in snap.checkIns {
            let e = CheckInEntry(date: r.date, weightKg: r.weightKg, sleepHours: r.sleepHours, steps: r.steps,
                                 ratings: r.ratings, measurements: r.measurements, note: r.note)
            e.activeMinutes = r.activeMinutes
            e.healthWorkoutCount = r.healthWorkoutCount
            context.insert(e)
            summary.checkIns += 1
        }
        for r in snap.foodEntries {
            let item = FoodItem(id: r.foodId ?? r.barcode ?? "restored-\(UUID().uuidString.prefix(8))", name: r.name, brand: r.brand,
                                barcode: r.barcode, per100: Per100(kcal: 0, protein: 0, carbs: 0, fat: 0), servingGrams: nil, servingLabel: nil)
            let e = FoodEntry(item: item, grams: r.grams, meal: MealSlot(rawValue: r.meal) ?? .snacks,
                              source: FoodSource(rawValue: r.source) ?? .manual, eatenAt: r.eatenAt)
            e.loggedAt = r.loggedAt
            e.kcal = r.kcal; e.protein = r.protein; e.carbs = r.carbs; e.fat = r.fat; e.fibre = r.fibre
            e.confidence = r.confidence
            e.sugar = r.sugar; e.satFat = r.satFat; e.sodiumMg = r.sodiumMg
            e.amountUnit = r.amountUnit
            context.insert(e)
            summary.foodEntries += 1
        }
        for r in snap.savedFoods ?? [] {
            guard let item = try? JSONDecoder().decode(FoodItem.self, from: r.itemData) else { continue }
            let f = SavedFood(item: item, isCustom: r.isCustom)
            f.isFavourite = r.isFavourite; f.lastUsed = r.lastUsed; f.useCount = r.useCount
            context.insert(f)
        }
        for r in snap.savedMeals ?? [] {
            let m = SavedMeal(name: r.name, items: [])
            m.itemsData = r.itemsData; m.createdAt = r.createdAt; m.lastUsed = r.lastUsed
            context.insert(m)
        }
        for r in snap.recipes ?? [] {
            let recipe = Recipe(name: r.name, ingredients: r.ingredients, servings: r.servings, cookedWeightGrams: r.cookedWeightGrams)
            recipe.createdAt = r.createdAt; recipe.lastUsed = r.lastUsed
            context.insert(recipe)
        }
        for d in snap.customPrograms ?? [] { context.insert(CustomProgram(draft: d)) }
        for w in snap.water ?? [] { context.insert(WaterEntry(date: w.date, ml: w.ml)) }
        for c in snap.cardio ?? [] {
            let session = CardioSession(date: c.date, kind: CardioKind(rawValue: c.kind) ?? .other, minutes: c.minutes,
                                        distanceKm: c.distanceKm, kcal: c.kcal, notes: c.notes)
            session.savedToHealth = c.savedToHealth ?? false
            context.insert(session)
        }
        for f in snap.fasting ?? [] {
            let fast = FastingSession(startedAt: f.startedAt, targetHours: f.targetHours)
            fast.endedAt = f.endedAt
            context.insert(fast)
        }
        for r in snap.supplements ?? [] {
            let entry = SupplementEntry(name: r.name, amount: r.amount, timing: r.timing, evidenceRaw: r.evidence, notes: r.notes)
            entry.isActive = r.isActive
            entry.createdAt = r.createdAt
            context.insert(entry)
        }
        summary.photos = try addPhotos(snap.progressPhotos, into: context)
        for r in snap.exerciseNotes { context.insert(ExerciseNote(exerciseId: r.exerciseId, text: r.text)) }
        for r in snap.workouts {
            var swaps: [Int: String] = [:]
            for (k, v) in r.swaps ?? [:] { if let i = Int(k) { swaps[i] = v } }
            let log = WorkoutLog(programId: r.programId, weekNumber: r.week, workoutPosition: r.workoutPosition ?? 0,
                                 workoutName: r.name, version: SessionVersion(rawValue: r.version) ?? .standard, swaps: swaps)
            log.startedAt = r.startedAt
            log.finishedAt = r.finishedAt
            log.notes = r.notes
            log.loadFactor = r.loadFactor ?? 1
            log.readinessChoiceRaw = r.readinessChoice ?? ""
            log.readinessCode = r.readinessCode ?? ""
            log.acceptedSuggestions = r.accepted ?? []
            log.declinedSuggestions = r.declined ?? []
            log.isFreestyle = r.isFreestyle ?? false
            log.freeExerciseIds = r.freeExerciseIds ?? []
            for (k, v) in r.extraSets ?? [:] { if let i = Int(k) { log.extraSets[i] = v } }
            log.savedToHealth = r.savedToHealth ?? false
            context.insert(log)
            let perExercise = Dictionary(grouping: r.sets, by: \.exerciseId).mapValues(\.count)
            for s in r.sets {
                let set = SetLog(exerciseId: s.exerciseId, slotOrder: s.slotOrder ?? 0, setIndex: s.setIndex, weight: s.weight,
                                 reps: s.reps, rpe: s.rpe, targetSets: s.targetSets ?? perExercise[s.exerciseId] ?? 1,
                                 targetReps: s.targetReps, minReps: s.minReps, maxRPE: s.maxRPE)
                set.completedAt = s.completedAt ?? r.startedAt
                context.insert(set)
                set.workout = log
            }
            summary.workouts += 1
        }

        let all = try context.fetch(FetchDescriptor<AppSettings>())
        let settings: AppSettings
        if let existing = all.first { settings = existing } else { settings = AppSettings(); context.insert(settings) }
        if !snap.consents.isEmpty { settings.consents = snap.consents }
        if let st = snap.settings {
            settings.barWeightKg = st.barWeightKg; settings.plateStock = st.plateStock; settings.warmupStyleRaw = st.warmupStyle
            settings.remindersEnabled = st.remindersEnabled; settings.reminderHour = st.reminderHour; settings.reminderMinute = st.reminderMinute
            if let x = st.hardDayExtraKcal { settings.hardDayExtraKcal = x }
            if let d = st.hardDays { settings.hardDays = d }
            if let h = st.healthAddBackPercent { settings.healthAddBackPercent = h }
            if let m = st.mealReminderMinutes { settings.mealReminderMinutes = m }
            if let x = st.lockEnabled { settings.lockEnabled = x }
            if let x = st.lockTimeoutSeconds { settings.lockTimeoutSeconds = x }
            if let x = st.videoChannel { settings.videoChannel = x }
            if let x = st.restAlerts { settings.restAlerts = x }
            if let x = st.saveWorkoutsToHealth { settings.saveWorkoutsToHealth = x }
            if let x = st.backupIncludesPhotos { settings.backupIncludesPhotos = x }
            // An older backup has no choice saved: SettingsUpkeep decides it from the restored entries.
            settings.showExtraTrackers = st.showExtraTrackers
            if let x = st.showFoodTracking { settings.showFoodTracking = x }
        }
        if settings.disclaimerAcceptedAt == nil { settings.disclaimerAcceptedAt = .now }
        settings.onboardingComplete = true
        try context.save()
        SettingsUpkeep.run(context)
        return summary
    }

    /// Adds the backup's progress photos that aren't on this phone yet; photos already here are never removed.
    /// A photo is already here when one with the same angle was taken within the same second. A record without
    /// the picture (older backups and safety copies) is linked back to its file if that file is still in the app.
    @MainActor
    static func addPhotos(_ records: [DataExport.Snapshot.PhotoRecord], into context: ModelContext) throws -> Int {
        var onPhone = try context.fetch(FetchDescriptor<ProgressPhoto>()).map { (date: $0.date, angle: $0.angleRaw, file: $0.fileName) }
        var added = 0
        for r in records {
            if onPhone.contains(where: { $0.angle == r.angle && abs($0.date.timeIntervalSince(r.date)) < 1 }) { continue }
            let angle = PhotoAngle(rawValue: r.angle) ?? .front
            var picked: String?
            if let data = r.imageData {
                picked = try? PhotoStore.save(data: data)
            } else if let f = r.fileName, PhotoStore.exists(f), !onPhone.contains(where: { $0.file == f }) {
                picked = f
            }
            guard let fileName = picked else { continue }
            context.insert(ProgressPhoto(date: r.date, angle: angle, fileName: fileName))
            onPhone.append((date: r.date, angle: r.angle, file: fileName))
            added += 1
        }
        return added
    }
}
