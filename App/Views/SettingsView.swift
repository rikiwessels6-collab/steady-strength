import SwiftUI
import SwiftData
import SteadyCore
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(ContentStore.self) private var store
    @Query private var settings: [AppSettings]
    @Query private var profiles: [UserProfile]
    @Query private var plans: [TrainingPlan]
    @Query private var checkInSettings: [CheckInSettings]
    @State private var reminderMessage: String?
    @State private var changingProgram = false
    @State private var changingGoal = false
    @State private var healthMessage: String?
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var confirmErase = false

    var body: some View {
        NavigationStack {
            Form {
                Group { // themed rows
                    if let p = profiles.first {
                        Section("You") {
                            HStack {
                                Text("Name")
                                TextField("Name", text: Binding(get: { p.name }, set: { p.name = $0 }))
                                    .multilineTextAlignment(.trailing)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.words)
                                    .accessibilityIdentifier("nameField")
                            }
                            LabeledContent("Age", value: "\(p.age)")
                            HStack {
                                Text("Weight")
                                Spacer()
                                WeightField(kg: Binding(get: { p.weightKg }, set: { p.weightKg = $0 }))
                                    .frame(maxWidth: 150)
                                Text("kg").foregroundStyle(.secondary)
                                Stepper("Weight", value: Binding(get: { p.weightKg }, set: { p.weightKg = $0 }), in: 30...300, step: 0.5)
                                    .labelsHidden()
                            }
                            Button { changingGoal = true } label: {
                                HStack {
                                    Text("Goal").foregroundStyle(.primary)
                                    Spacer()
                                    Text(p.goal.label).foregroundStyle(.secondary)
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                                }
                            }
                            .accessibilityIdentifier("changeGoal")
                        }
                    }
                    Section {
                        ThemePicker()
                    } header: { Text("Colour theme") } footer: {
                        Text("Changes the whole app straight away. Daylight is a light theme; the others are dark. Saved on this phone only.")
                    }
                    if let plan = plans.first, let content = store.content {
                        Section {
                            Button { changingProgram = true } label: {
                                HStack {
                                    Text("Program").foregroundStyle(.primary)
                                    Spacer()
                                    Text(content.program(plan.programId)?.name ?? plan.programId).foregroundStyle(.secondary)
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                                }
                            }
                            .accessibilityIdentifier("changeProgram")
                            Picker("Equipment", selection: Binding(
                                get: { plan.equipmentProfileId },
                                set: { id in
                                    plan.equipmentProfileId = id
                                    if let prof = content.equipment.profile(id) { plan.equipment = prof.equipment }
                                })) {
                                ForEach(content.equipment.profiles) { Text($0.name).tag($0.id) }
                            }
                            Stepper(value: Binding(get: { plan.upperIncrement }, set: { plan.upperIncrement = $0 }), in: 0.5...5, step: 0.5) {
                                LabeledContent("Upper-body step", value: "\(NumberText.format(plan.upperIncrement)) kg")
                            }
                            Stepper(value: Binding(get: { plan.lowerIncrement }, set: { plan.lowerIncrement = $0 }), in: 1...10, step: 0.5) {
                                LabeledContent("Squat and deadlift step", value: "\(NumberText.format(plan.lowerIncrement)) kg")
                            }
                            Stepper(value: Binding(get: { plan.smallIncrement }, set: { plan.smallIncrement = $0 }), in: 0.25...2.5, step: 0.25) {
                                LabeledContent("Small-lift step", value: "\(NumberText.format(plan.smallIncrement)) kg")
                            }
                            .accessibilityIdentifier("smallStep")
                            HStack {
                                Text("Video channel")
                                TextField("Any channel", text: Binding(get: { settings.first?.videoChannel ?? "" },
                                                                        set: { settings.first?.videoChannel = $0 }))
                                    .multilineTextAlignment(.trailing)
                                    .autocorrectionDisabled()
                                    .accessibilityIdentifier("videoChannel")
                            }
                            NavigationLink("My exercises") { MyExercisesView() }
                                .accessibilityIdentifier("myExercises")
                            NavigationLink("Bar, plates and warm-ups") { PlateCalculatorView() }
                                .accessibilityIdentifier("platesLink")
                        } header: { Text("Training") } footer: {
                            Text("Change equipment when you're somewhere different, such as a hotel; exercises are swapped automatically. Weight steps are how much the app suggests adding after a good session; you always confirm. The small-lift step is for accessory and isolation work such as lateral raises, curls and shoulder exercises, and is never more than the upper-body step. Video channel is optional: leave it empty to search all of YouTube for technique, or type a channel you prefer.")
                        }
                    }
                    if let s = settings.first {
                        Section {
                            Toggle("Use Apple Health", isOn: Binding(
                                get: { s.consents[DataType.appleHealth.rawValue] != nil },
                                set: { on in
                                    if on {
                                        Task {
                                            if await HealthService.requestAccess() {
                                                s.consents[DataType.appleHealth.rawValue] = .now; healthMessage = nil
                                            } else {
                                                s.consents[DataType.appleHealth.rawValue] = nil
                                                healthMessage = HealthService.isAvailable
                                                    ? "Couldn't ask Apple Health. Try again."
                                                    : "Apple Health isn't available on this device."
                                            }
                                        }
                                    } else {
                                        s.consents[DataType.appleHealth.rawValue] = nil
                                    }
                                }))
                                .accessibilityIdentifier("healthToggle")
                            if s.consents[DataType.appleHealth.rawValue] != nil {
                                Button("Review what Steady Strength can read") {
                                    Task { _ = await HealthService.requestAccess() }
                                }
                                .accessibilityIdentifier("reviewHealth")
                            }
                            if s.consents[DataType.appleHealth.rawValue] != nil {
                                Toggle("Save my workouts to Apple Health", isOn: Binding(
                                    get: { s.saveWorkoutsToHealth },
                                    set: { on in
                                        if on {
                                            Task {
                                                if await HealthService.requestWorkoutWriteAccess() {
                                                    s.saveWorkoutsToHealth = true; healthMessage = nil
                                                } else {
                                                    s.saveWorkoutsToHealth = false
                                                    healthMessage = "Apple Health didn't allow saving workouts. Allow it in the iPhone Settings app, then Health, then Data Access, then Steady Strength."
                                                }
                                            }
                                        } else {
                                            s.saveWorkoutsToHealth = false
                                        }
                                    }))
                                    .accessibilityIdentifier("saveToHealthToggle")
                            }
                            if let healthMessage { Text(healthMessage).font(.footnote).foregroundStyle(.secondary) }
                        } header: { Text("Apple Health") } footer: {
                            Text("Reads your daily steps, sleep, workouts and body weight so your check-in can fill itself in and Progress can show your week. Finished workouts are saved to Health only if you switch that on, so they count towards your Activity rings. Nothing is shared. To change what the app can read, open the iPhone Settings app, then Health, then Data Access.")
                        }
                        Section {
                            Toggle("Remind me", isOn: Binding(
                                get: { s.remindersEnabled },
                                set: { on in
                                    if on {
                                        Task {
                                            if await ReminderService.enable() {
                                                s.remindersEnabled = true; reminderMessage = nil
                                                await rescheduleReminders(s)
                                            } else {
                                                s.remindersEnabled = false
                                                reminderMessage = "Notifications are off for Steady Strength. You can allow them in the iPhone Settings app."
                                            }
                                        }
                                    } else {
                                        s.remindersEnabled = false
                                        Task { await ReminderService.schedule([]) }
                                    }
                                }))
                                .accessibilityIdentifier("remindersToggle")
                            if s.remindersEnabled {
                                DatePicker("At", selection: Binding(
                                    get: { Calendar.current.date(bySettingHour: s.reminderHour, minute: s.reminderMinute, second: 0, of: .now) ?? .now },
                                    set: { d in
                                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                                        s.reminderHour = c.hour ?? 7; s.reminderMinute = c.minute ?? 0
                                        Task { await rescheduleReminders(s) }
                                    }), displayedComponents: .hourAndMinute)
                            }
                            Toggle("Alert me when rest ends", isOn: Binding(
                                get: { s.restAlerts },
                                set: { on in
                                    if on {
                                        Task {
                                            if await ReminderService.enable() {
                                                s.restAlerts = true; reminderMessage = nil
                                            } else {
                                                s.restAlerts = false
                                                reminderMessage = "Notifications are off for Steady Strength. You can allow them in the iPhone Settings app."
                                            }
                                        }
                                    } else {
                                        s.restAlerts = false
                                        RestAlert.cancel()
                                    }
                                }))
                                .accessibilityIdentifier("restAlertsToggle")
                            if let reminderMessage { Text(reminderMessage).font(.footnote).foregroundStyle(.secondary) }
                        } header: { Text("Reminders") } footer: {
                            Text("A reminder on your training days and your check-in day, and an alert when a rest timer ends so you can lock your phone between sets. They're set on this phone only.")
                        }
                        if s.showFoodTracking { MealReminderSection(settings: s) }
                        Section("Security") {
                            Toggle("Lock with \(AppLock.biometryName)", isOn: Binding(get: { s.lockEnabled }, set: { s.lockEnabled = $0 }))
                                .accessibilityIdentifier("lockToggle")
                            Picker("Lock after", selection: Binding(get: { s.lockTimeoutSeconds }, set: { s.lockTimeoutSeconds = $0 })) {
                                ForEach(LockPolicy.timeoutChoices, id: \.seconds) { Text($0.label).tag($0.seconds) }
                            }
                            .disabled(!s.lockEnabled)
                        }
                    }
                    if let s = settings.first {
                        Section {
                            Toggle("Track food", isOn: Binding(get: { s.showFoodTracking }, set: { on in
                                s.showFoodTracking = on
                                try? context.save()
                                Task { await MealReminderService.refresh(context) }
                            }))
                            .accessibilityIdentifier("foodTrackingToggle")
                        } header: { Text("Food") } footer: {
                            Text("Off hides the Food tab, the food card on Today and meal reminders. Your weights still go up from your training. Everything you logged, your saved meals and recipes stay on your phone and in your backups, and come back when you switch it on.")
                        }
                        Section {
                            Toggle("Show extra trackers", isOn: Binding(get: { s.showExtraTrackers == true },
                                                                        set: { s.showExtraTrackers = $0 }))
                                .accessibilityIdentifier("extraTrackersToggle")
                        } header: { Text("Extra trackers") } footer: {
                            Text("Daily habits (water, protein, steps and sleep ticks), fasting and supplements, on Progress. Turning this off only hides them: anything you logged stays on your phone and in your backups.")
                        }
                    }
                    if let c = checkInSettings.first {
                        Section {
                            if settings.first?.showExtraTrackers == true {
                                Stepper(value: Binding(get: { c.waterGoalMl }, set: { c.waterGoalMl = $0 }), in: 500...6000, step: 250) {
                                    LabeledContent("Water", value: "\(NumberText.format(Double(c.waterGoalMl) / 1000)) L")
                                }
                            }
                            Stepper(value: Binding(get: { c.stepsGoal }, set: { c.stepsGoal = $0 }), in: 1000...30000, step: 500) {
                                LabeledContent("Steps", value: c.stepsGoal.formatted())
                            }
                            Stepper(value: Binding(get: { c.sleepGoalHours }, set: { c.sleepGoalHours = $0 }), in: 5...10, step: 0.5) {
                                LabeledContent("Sleep", value: "\(NumberText.format(c.sleepGoalHours)) h")
                            }
                        } header: { Text("Daily goals") } footer: {
                            Text("Used on Progress. Steps and sleep come from Apple Health; protein comes from your food targets.")
                        }
                    }
                    if let s = settings.first {
                        Section {
                            Stepper(value: Binding(get: { s.hardDayExtraKcal }, set: { s.hardDayExtraKcal = $0 }), in: 0...800, step: 50) {
                                LabeledContent("Extra on hard days", value: s.hardDayExtraKcal == 0 ? "Off" : "\(s.hardDayExtraKcal) kcal")
                            }
                            .accessibilityIdentifier("hardDayExtra")
                            Picker("Add back from Apple Health", selection: Binding(get: { s.healthAddBackPercent }, set: { s.healthAddBackPercent = $0 })) {
                                Text("Off").tag(0); Text("25%").tag(25); Text("50%").tag(50); Text("75%").tag(75); Text("100%").tag(100)
                            }
                            .accessibilityIdentifier("healthAddBack")
                        } header: { Text("Hard training days") } footer: {
                            Text("Tap the flame on the food card to mark a day you train harder; that day's target rises by the extra above, all as carbs. Workouts and runs recorded in Apple Health (from your watch or other apps) can add back a share of their active calories instead. Watch estimates vary, so a share is safer than all of it. On a marked day the larger of the two is used, never both. Your weekly calorie suggestion still follows your weight trend.")
                        }
                    }
                    AutoBackupSection()
                    Section("Privacy") {
                        NavigationLink("Privacy policy") { PrivacyPolicyView() }
                        if let s = settings.first {
                            NavigationLink("What the app keeps") { ConsentList(settings: s) }
                        }
                        Button("Export my data") {
                            do {
                                exportURL = try DataExport.write(context)
                                settings.first?.lastBackupAt = .now
                                try? context.save()
                            } catch { exportError = error.localizedDescription }
                        }
                        if let url = exportURL {
                            ShareLink(item: url) { Label("Share export file", systemImage: "square.and.arrow.up") }
                        }
                        if let last = settings.first?.lastBackupAt {
                            Text("Last backup file made \(last.formatted(date: .abbreviated, time: .omitted)). Save it to Files or iCloud Drive with Share.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        RestoreBackupButton()
                        UndoRestoreButton()
                        Button("Erase all my data", role: .destructive) { confirmErase = true }
                    }
                    Section("About") {
                        LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
                        Text("Programs by RW Fitness. Exercise data compiled for this app.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .listRowBackground(Color.surface)
            }
            .themedList()
            .navigationTitle("Settings")
            .sheet(isPresented: $changingProgram) { ChangeProgramView() }
            .sheet(isPresented: $changingGoal) { GoalChangeView() }
            .confirmationDialog("Erase everything?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase all my data", role: .destructive) {
                    try? Persistence.eraseAll(context)
                    context.insert(AppSettings())
                    try? context.save()
                }
            } message: {
                Text("Deletes your profile, plan, targets and settings from this phone. This can't be undone. Export first if you want a copy.")
            }
            .alert("Export failed", isPresented: .constant(exportError != nil)) {
                Button("OK") { exportError = nil }
            } message: { Text(exportError ?? "") }
        }
    }
}

extension SettingsView {
    @MainActor func rescheduleReminders(_ s: AppSettings) async {
        let slots = Reminders.slots(trainingWeekdays: plans.first?.preferredWeekdays ?? [],
                                    checkInWeekday: checkInSettings.first?.weekday,
                                    hour: s.reminderHour, minute: s.reminderMinute)
        await ReminderService.schedule(slots)
    }
}

struct ConsentList: View {
    @Bindable var settings: AppSettings
    var body: some View {
        Form {
            Group { // themed rows
                ForEach(DataType.allCases) { type in
                    Toggle(isOn: Binding(
                        get: { settings.consents[type.rawValue] != nil },
                        set: { on in settings.consents[type.rawValue] = on ? .now : nil })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(type.title)
                            Text(type.detail).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(type.required || type == .appleHealth)
                }
            }
            .listRowBackground(Color.surface)
        }
        .themedList()
        .navigationTitle("What the app keeps")
    }
}

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Group {
                    Text("Privacy policy").font(.title.bold())
                    Text("Last updated: November 2026").foregroundStyle(.secondary)
                    Text("Steady Strength is a personal training, nutrition and check-in app. This policy explains what it keeps and where.")
                    heading("What's stored, and where")
                    Text("Your profile, training plan and history, food log, targets, check-ins, measurements and progress photos are stored only on your iPhone, in the app's own storage, encrypted by iOS. There is no Steady Strength account and no Steady Strength server.")
                    heading("What leaves your phone")
                    Text("• Barcode lookups send only the barcode number to Open Food Facts to find the product.\n• Demo video searches open YouTube in Safari; YouTube's own privacy policy applies there.\n• If you later turn on iCloud sync, your data is stored in your own iCloud account, encrypted by Apple.\n• If you connect Strava, the app reads your activities from Strava.\nNothing else is sent anywhere, and nothing is shared without you choosing to share it.")
                }
                Group {
                    heading("Apple Health")
                    Text("If you turn it on, the app reads only your daily steps and body weight, to fill in your check-in. It never writes to Health. Health data stays on your phone and is never used for advertising, sold, or shared with third parties.")
                    heading("Photos and Face ID")
                    Text("Progress photos stay inside the app behind the lock and are never analysed. Face ID is handled entirely by iOS; the app never receives face data.")
                    heading("Your choices")
                    Text("You can change what the app keeps in Settings › What the app keeps, export everything as a file, or erase all your data at any time. Deleting the app also deletes its data from the phone.")
                    heading("Sensitive information")
                    Text("Health information is sensitive information under the Australian Privacy Act 1988. Because it stays on your device and is not collected by us, we do not hold it.")
                    heading("Contact")
                    Text("Questions: contact RW Fitness.")
                }
            }
            .padding()
        }
        .themedList()
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func heading(_ s: String) -> some View { Text(s).font(.headline).padding(.top, 4) }
}


/// A weight box you can type into. It only checks the number when you finish (tap Done or leave the box),
/// so typing 82.5 works digit by digit. Numbers outside 30 to 300 kg are ignored and the old value comes back.
struct WeightField: View {
    @Binding var kg: Double
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("kg", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .accessibilityIdentifier("weightField")
            if focused {
                Button("Done") { focused = false }.font(.footnote.weight(.semibold))
            }
        }
        .onAppear { text = Self.display(kg) }
        .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
        .onChange(of: kg) { _, new in if !focused { text = Self.display(new) } }
        .onSubmit { commit() }
    }

    private func commit() {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        if let value = Double(cleaned), value >= 30, value <= 300 { kg = (value * 10).rounded() / 10 }
        text = Self.display(kg)
    }

    static func display(_ value: Double) -> String { NumberText.format((value * 10).rounded() / 10) }
}

/// Settings › Weekly backup: pick a folder in Files and a backup file is saved there once a week.
struct AutoBackupSection: View {
    @Environment(\.modelContext) private var context
    @Query private var settings: [AppSettings]
    @State private var picking = false
    @State private var folder: String?
    @State private var lastAt: Date?
    @State private var problem: String?

    var body: some View {
        Section {
            if folder == nil {
                LabeledContent("Weekly backup", value: "Off")
                    .accessibilityIdentifier("weeklyBackupOff")
            }
            if let folder {
                LabeledContent("Folder", value: folder)
                LabeledContent("Last saved", value: lastAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Not yet")
                Button("Back up now") { AutoBackup.run(context); refresh() }
                    .accessibilityIdentifier("backupNow")
            }
            Button(folder == nil ? "Choose a backup folder" : "Change folder") { picking = true }
                .accessibilityIdentifier("chooseBackupFolder")
                .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
                    var failure: String?
                    switch result {
                    case .success(let url):
                        do { try AutoBackup.choose(url, context: context) } catch { failure = error.localizedDescription }
                    case .failure(let error):
                        failure = error.localizedDescription
                    }
                    refresh()
                    if let failure { problem = failure }
                }
            if folder != nil {
                Button("Stop weekly backups", role: .destructive) { AutoBackup.stop(); refresh() }
            }
            if let s = settings.first {
                Toggle("Include progress photos", isOn: Binding(get: { s.backupIncludesPhotos }, set: { s.backupIncludesPhotos = $0 }))
                    .accessibilityIdentifier("backupPhotos")
            }
            if let safety = SafetyCopies.latest() {
                LabeledContent("Safety copy on this phone", value: safety.date.formatted(date: .abbreviated, time: .shortened))
            }
            if let problem { Text(problem).font(.footnote).foregroundStyle(.red) }
        } header: { Text("Weekly backup") } footer: {
            Text("Weekly backups are off until you choose a folder in Files (for example iCloud Drive or On My iPhone); iPhone only lets an app save there once you pick it. Then, once a week when you open the app, a full backup file is saved there. The newest 8 are kept and older ones removed. With Include progress photos on, the pictures go in the file too (it gets bigger); off, only their dates do. A file in iCloud Drive is stored in your iCloud account, not only on this phone. To restore, use Restore from a backup and pick one of these files. Separately, the app keeps a safety copy inside itself each day you open it and before every restore (the newest 3 of each); these stay on this phone.")
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        folder = AutoBackup.isOn ? (AutoBackup.folderName ?? "Unavailable") : nil
        lastAt = AutoBackup.lastAt
        problem = AutoBackup.lastError
    }
}

/// Settings › Food reminders: a nudge at a set time for each chosen meal, only if nothing is logged in it yet.
struct MealReminderSection: View {
    @Bindable var settings: AppSettings
    @Environment(\.modelContext) private var context
    @State private var message: String?

    var body: some View {
        Section {
            ForEach([MealSlot.breakfast, .lunch, .dinner]) { meal in
                Toggle(meal.label, isOn: Binding(get: { settings.mealReminderMinutes[meal.rawValue] != nil },
                                                 set: { setOn($0, meal) }))
                    .accessibilityIdentifier("mealReminder-\(meal.rawValue)")
                if let minutes = settings.mealReminderMinutes[meal.rawValue] {
                    DatePicker("Remind at", selection: Binding(
                        get: { Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now },
                        set: { d in
                            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                            settings.mealReminderMinutes[meal.rawValue] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                            refresh()
                        }), displayedComponents: .hourAndMinute)
                        .padding(.leading)
                }
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("Food reminders") } footer: {
            Text("A nudge at the time you pick, only on days that meal is still empty. Logging the meal cancels that day's nudge, and tapping one opens Add for that meal, where you can search or scan.")
        }
    }

    private func setOn(_ on: Bool, _ meal: MealSlot) {
        guard on else {
            settings.mealReminderMinutes[meal.rawValue] = nil
            refresh()
            return
        }
        Task {
            if await ReminderService.enable() {
                message = nil
                settings.mealReminderMinutes[meal.rawValue] = MealReminders.defaultTimes[meal] ?? 720
                refresh()
            } else {
                message = "Notifications are off for Steady Strength. You can allow them in the iPhone Settings app."
            }
        }
    }

    private func refresh() {
        try? context.save()
        Task { await MealReminderService.refresh(context) }
    }
}

/// Settings › Privacy: brings back what was on this phone before the last restore, from the safety copy saved then.
struct UndoRestoreButton: View {
    @Environment(\.modelContext) private var context
    @State private var askFirst: SafetyCopies.Copy?
    @State private var result: String?

    var body: some View {
        // Read each time the section is drawn, so a restore made a moment ago shows up.
        if let copy = SafetyCopies.latest(.beforeRestore) {
            Button("Undo last restore") { askFirst = copy }
                .accessibilityIdentifier("undoRestore")
                .confirmationDialog("Undo the last restore?",
                                    isPresented: Binding(get: { askFirst != nil }, set: { if !$0 { askFirst = nil } }),
                                    titleVisibility: .visible, presenting: askFirst) { c in
                    Button("Bring back the earlier data", role: .destructive) { undo(c) }
                } message: { c in
                    Text("This puts back what was on this phone before the restore on \(c.date.formatted(date: .abbreviated, time: .shortened)). What's here now is kept as a safety copy first.")
                }
                .alert("Backup", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
                    Button("OK") { result = nil }
                } message: { Text(result ?? "") }
        }
    }

    private func undo(_ copy: SafetyCopies.Copy) {
        do {
            let snap = try DataImport.decode(try Data(contentsOf: copy.url))
            result = try DataImport.restore(snap, into: context).text
        } catch {
            result = error.localizedDescription
        }
    }
}
