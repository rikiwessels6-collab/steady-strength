import SwiftUI
import SwiftData
import SteadyCore

struct OnboardingFlow: View {
    @Environment(ContentStore.self) private var store
    @Environment(\.modelContext) private var context
    @Query private var settings: [AppSettings]
    @State private var draft = OnboardingDraft()
    @State private var saveError: String?
    @State private var prepared = false

    var body: some View {
        if let content = store.content {
            NavigationStack {
                VStack(spacing: 0) {
                    let steps = draft.steps
                    let index = steps.firstIndex(of: draft.step) ?? 0
                    ProgressView(value: Double(index), total: Double(steps.count - 1))
                        .padding(.horizontal)
                        .accessibilityLabel("Step \(index + 1) of \(steps.count)")
                    stepView(content)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    footer(content)
                }
                .themedList()
                .navigationTitle(draft.step.title)
                .navigationBarTitleDisplayMode(.inline)
                .alert("Couldn't save", isPresented: .constant(saveError != nil)) {
                    Button("OK") { saveError = nil }
                } message: { Text(saveError ?? "") }
            }
            .onAppear {
                if !prepared { draft.applyDefaults(from: content); prepared = true }
            }
        }
    }

    @ViewBuilder
    private func stepView(_ content: BundledContent) -> some View {
        switch draft.step {
        case .welcome: WelcomeStep()
        case .health: HealthStep(draft: draft)
        case .goals: GoalStep(draft: draft)
        case .equipment: EquipmentStep(draft: draft, catalog: content.equipment)
        case .schedule: TrainingDays(draft: draft)
        case .profile: ProfileStep(draft: draft)
        case .review: ReviewStep(draft: draft, content: content)
        }
    }

    private func footer(_ content: BundledContent) -> some View {
        HStack(spacing: 12) {
            if draft.step != .welcome {
                Button("Back") { withAnimation { draft.back(content) } }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("onboardingBack")
            }
            Button {
                if draft.step == .review {
                    do { try draft.save(into: context, settings: settings.first) } catch { saveError = error.localizedDescription }
                } else {
                    withAnimation { draft.next(content) }
                }
            } label: {
                Text(draft.step == .review ? "Start my plan" : draft.step == .welcome ? "Get started" : "Continue")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .prominentButton()
            .disabled(!draft.canContinue)
            .accessibilityIdentifier("onboardingNext")
        }
        .padding()
        .background(.bar)
    }
}

// MARK: - Steps

struct WelcomeStep: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image("LaunchLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                    .accessibilityHidden(true)
                Text("Steady Strength")
                    .font(.largeTitle.bold())
                Text("Strength training that adapts to your week, your energy and your gym, with food and weekly check-ins in one place.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text("A few quick questions: your goal, where you train, your days and a little about you. Apple Health, reminders and food targets can be changed later in Settings.")
                    .font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 12) {
                    Label("Programs that progress your weights for you", systemImage: "chart.line.uptrend.xyaxis")
                    Label("Swaps for any exercise when equipment isn't free", systemImage: "arrow.triangle.swap")
                    Label("Shorter versions for busy or low-energy days", systemImage: "clock")
                    Label("Your data stays on this phone", systemImage: "lock.shield")
                }
                .font(.body)
                RestoreBackupButton(title: "I already have a backup", confirm: false)
                    .font(.subheadline)
            }
            .padding()
        }
    }
}

struct HealthStep: View {
    @Bindable var draft: OnboardingDraft
    var body: some View {
        Form {
            Group { // themed rows
                Section {
                    Text("Check with your doctor before starting a new exercise or nutrition program, especially if you have a medical condition, an injury, are pregnant, or haven't exercised for a while.")
                    Text("Steady Strength gives general training and nutrition guidance. It isn't medical advice and doesn't diagnose anything.")
                }
                Section("Stop and get checked if you have") {
                    Text("Chest pain, fainting or severe dizziness, unusual breathlessness, palpitations, sharp or lasting joint pain, pelvic heaviness or leaking, or unusually heavy bleeding.")
                }
                Section {
                    Toggle("I understand", isOn: $draft.acceptedDisclaimer)
                        .accessibilityIdentifier("acceptDisclaimer")
                }
                Section("Your data") {
                    Text("Everything stays on this iPhone, encrypted by iOS and locked with \(AppLock.biometryName). Nothing is sold, used for advertising or sent anywhere without asking you first.")
                    NavigationLink("Read the privacy policy") { PrivacyPolicyView() }
                }
            }
            .listRowBackground(Color.surface)
        }
    }
}

struct ProfileStep: View {
    @Bindable var draft: OnboardingDraft
    private let years = Array((1940...(Calendar.current.component(.year, from: .now) - 16)).reversed())

    var body: some View {
        Form {
            Group { // themed rows
                Section {
                    TextField("First name", text: $draft.name)
                        .textContentType(.givenName)
                        .accessibilityIdentifier("nameField")
                    Picker("Year of birth", selection: $draft.birthYear) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                    Picker("Sex", selection: $draft.sex) {
                        ForEach(Sex.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: { Text("Used to estimate your energy needs.") }
                Section("Body") {
                    Stepper(value: $draft.heightCm, in: 120...220, step: 1) {
                        LabeledContent("Height", value: "\(Int(draft.heightCm)) cm")
                    }
                    Stepper(value: $draft.weightKg, in: 35...250, step: 0.5) {
                        LabeledContent("Weight", value: String(format: "%.1f kg", draft.weightKg))
                    }
                }
                if draft.sex == .female {
                    Section {
                        Toggle("I'm perimenopausal or menopausal", isOn: $draft.perimenopause)
                            .onChange(of: draft.perimenopause) { _, on in if on { draft.applyPerimenopauseDefaults() } }
                    } footer: {
                        Text("Optional. Turns on defaults suited to this stage: heavier strength work, higher protein, a trend line for weight, and private daily check-ins for energy, sleep and symptoms. You can change any of them.")
                    }
                }
            }
            .listRowBackground(Color.surface)
        }
    }
}

struct GoalStep: View {
    @Bindable var draft: OnboardingDraft
    var body: some View {
        Form {
            Group { // themed rows
                Section("Main goal") {
                    Picker("Goal", selection: $draft.goal) {
                        ForEach(Goal.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section("Strength training experience") {
                    Picker("Experience", selection: $draft.experience) {
                        ForEach(Experience.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section("Activity outside training") {
                    Picker("Activity", selection: $draft.activity) {
                        ForEach(ActivityLevel.allCases, id: \.self) { level in
                            VStack(alignment: .leading) {
                                Text(level.label)
                                Text(level.detail).font(.footnote).foregroundStyle(.secondary)
                            }
                            .tag(level)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .listRowBackground(Color.surface)
        }
    }
}

struct EquipmentStep: View {
    @Bindable var draft: OnboardingDraft
    let catalog: EquipmentCatalog
    var body: some View {
        Form {
            Group { // themed rows
                Section {
                    ForEach(catalog.profiles) { profile in
                        Button {
                            draft.selectEquipmentProfile(profile)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name).foregroundStyle(.primary)
                                    Text(profile.description).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if draft.equipmentProfileId == profile.id {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                        .accessibilityAddTraits(draft.equipmentProfileId == profile.id ? .isSelected : [])
                    }
                } header: { Text("Where do you usually train?") } footer: {
                    Text("When something isn't available, or is busy, the app swaps in the closest exercise. You can change this any day, for example in a hotel.")
                }
            }
            .listRowBackground(Color.surface)
        }
    }
}

struct TrainingDays: View {
    @Bindable var draft: OnboardingDraft

    var body: some View {
        Form {
            Group { // themed rows
                Section {
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { weekday in
                        Toggle(weekdayNames[weekday - 1], isOn: Binding(
                            get: { draft.preferredWeekdays.contains(weekday) },
                            set: { selected in
                                if selected != draft.preferredWeekdays.contains(weekday) { draft.toggleDay(weekday) }
                            }
                        ))
                    }
                } header: {
                    Text("Choose 2 to 6 training days")
                } footer: {
                    Text("Your workouts follow a rotation, so you can move a session if your week changes.")
                }
            }
            .listRowBackground(Color.surface)
        }
    }
}

struct ReviewStep: View {
    @Bindable var draft: OnboardingDraft
    let content: BundledContent
    var body: some View {
        let t = draft.targets()
        let program = draft.programId.flatMap { content.program($0) }
        Form {
            Group { // themed rows
                Section("Training") {
                    LabeledContent("Program", value: program?.name ?? "-")
                    LabeledContent("Days", value: draft.preferredWeekdays.sorted().map { weekdayShortNames[$0 - 1] }.joined(separator: ", "))
                    LabeledContent("Equipment", value: content.equipment.profile(draft.equipmentProfileId)?.name ?? "Custom")
                    if let first = program?.weeks.first?.workouts.first {
                        LabeledContent("First session", value: "\(first.name), about \(first.estimatedMinutes) min")
                    }
                    ForEach(draft.commitments) { c in
                        LabeledContent(c.name, value: weekdayNames[c.weekday - 1])
                    }
                }
                Section("Food") {
                    LabeledContent("Calories", value: "\(t.calories) kcal")
                    LabeledContent("Protein", value: "\(t.protein) g")
                }
                Section("Check-in") {
                    LabeledContent("Day", value: weekdayNames[draft.checkInWeekday - 1])
                    LabeledContent("Sleep goal", value: String(format: "%g h", draft.sleepGoal))
                    LabeledContent("Steps goal", value: draft.stepsGoal.formatted())
                }
                Section {
                    Text("You can connect Apple Health and turn on reminders in Settings when you need them.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .listRowBackground(Color.surface)
        }
    }
}
