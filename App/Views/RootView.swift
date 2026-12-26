import SwiftUI
import SwiftData
import SteadyCore

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @Query private var settings: [AppSettings]
    @Query private var customExercises: [CustomExercise]
    @Query private var customPrograms: [CustomProgram]
    @Query(filter: #Predicate<WorkoutLog> { $0.finishedAt == nil }) private var openWorkouts: [WorkoutLog]
    @State private var lock = AppLock()
    @State private var content = ContentStore()

    private var current: AppSettings? { settings.first }

    /// True while a workout is unfinished and was started, or had a set logged, in the last 3 hours.
    private var workoutInProgress: Bool {
        let latest = openWorkouts.map { log in ([log.startedAt] + log.sets.map(\.completedAt)).max() ?? log.startedAt }
        return LockPolicy.workoutInProgress(lastActivity: latest, now: .now)
    }

    var body: some View {
        ZStack {
            switch content.state {
            case .loading:
                ProgressView("Loading your programs")
            case .failed(let message):
                ContentUnavailableView("Couldn't load programs", systemImage: "exclamationmark.triangle",
                                       description: Text(message))
            case .ready:
                if current?.onboardingComplete == true {
                    MainTabView()
                } else {
                    OnboardingFlow()
                }
            }
            if lock.isLocked {
                LockScreen()
                    .transition(.opacity)
            } else if scenePhase != .active && lock.enabled {
                // Hides health data in the app switcher.
                PrivacyShield()
            }
        }
        .environment(lock)
        .environment(content)
        .preferredColorScheme(ThemeStore.shared.palette.scheme)
        .tint(Color.gold)
        .task {
            await content.load()
            // Programs you built need the loaded library and the built-in weekly plan.
            ProgramBuilderSync.refresh(customPrograms, store: content)
            if current == nil {
                context.insert(AppSettings())
                try? context.save()
            }
            SettingsUpkeep.run(context)
            syncLock()
            lock.lockNow(workoutInProgress: workoutInProgress)
            backupIfDue()
            if ProcessInfo.processInfo.arguments.contains("-UITestForceLock") {
                lock.configure(enabled: true, timeoutSeconds: 0)
                lock.lockNow()
            }
        }
        .task(id: customExercises.map { "\($0.exerciseId)|\($0.name)|\($0.primaryMuscle)|\($0.secondaryMuscle ?? "")|\($0.kind)|\($0.loadable)|\($0.unilateral)|\($0.timed)" }) {
            content.setCustom(customExercises.map(\.asExercise))
        }
        .task(id: customPrograms.map { "\($0.programId)|\($0.updatedAt.timeIntervalSince1970)" }) {
            ProgramBuilderSync.refresh(customPrograms, store: content)
        }
        .onChange(of: current?.lockEnabled) { _, _ in syncLock() }
        .onChange(of: current?.lockTimeoutSeconds) { _, _ in syncLock() }
        .onChange(of: current?.onboardingComplete) { _, _ in syncLock() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: lock.didEnterBackground()
            case .active:
                lock.willEnterForeground(workoutInProgress: workoutInProgress)
                backupIfDue()
            default: break
            }
        }
    }

    /// The daily safety copy on this phone, and the weekly backup once a folder has been chosen.
    private func backupIfDue() {
        guard case .ready = content.state, current?.onboardingComplete == true, !Persistence.isUITest else { return }
        SafetyCopies.saveDailyIfDue(context)
        AutoBackup.runIfDue(context)
        Task { await MealReminderService.refresh(context) }
    }

    /// The lock only applies once onboarding is finished and it's switched on.
    private func syncLock() {
        if ProcessInfo.processInfo.arguments.contains("-UITestForceLock") { return }
        guard let s = current else { return }
        lock.configure(enabled: s.onboardingComplete && s.lockEnabled, timeoutSeconds: s.lockTimeoutSeconds)
    }
}

struct LockScreen: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Color.night.ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(LinearGradient.brand)
                    .accessibilityHidden(true)
                Text("Steady Strength is locked")
                    .font(.title2.bold())
                    .foregroundStyle(Color.ink)
                if let error = lock.lastError {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(Color.inkMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                Spacer()
                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label("Unlock with \(AppLock.biometryName)", systemImage: AppLock.biometrySymbol)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.gold)
                .foregroundStyle(Color.night)
                .padding(.horizontal, 24)
                .accessibilityIdentifier("unlockButton")
                Spacer().frame(height: 40)
            }
        }
        .task {
            // Ask for Face ID straight away (not under UI tests, which tap the button).
            if !ProcessInfo.processInfo.arguments.contains("-UITestBypassAuth") { await lock.unlock() }
        }
    }
}

struct PrivacyShield: View {
    var body: some View {
        ZStack {
            Color.night.ignoresSafeArea()
            Text("Steady Strength")
                .font(.title.bold())
                .foregroundStyle(Color.ink)
        }
        .accessibilityHidden(true)
    }
}
