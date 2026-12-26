import SwiftUI
import SwiftData
import SteadyCore

/// Switching programs. Your history is kept; the new program starts at week 1, or where you left it if you choose.
enum ProgramSwitch {
    /// Points the plan at a new program from week 1. 1RMs entered here are merged in (blank ones are kept as they were).
    static func apply(_ plan: TrainingPlan, to program: Program, oneRepMaxes: [String: Double] = [:], today: Date = .now,
                      resumeAt: Int? = nil) {
        plan.programId = program.id
        plan.nextSessionIndex = resumeAt ?? 0
        plan.startDate = Calendar.current.startOfDay(for: today)
        for (lift, kg) in oneRepMaxes where kg > 0 { plan.oneRepMaxes[lift] = kg }
    }
}

extension ProgramSwitch {
    /// Where you left a program you used before (from finished sessions in your history), or nil.
    @MainActor
    static func resumePoint(for program: Program, plan: TrainingPlan, in context: ModelContext) -> Int? {
        let id = program.id
        let logs = (try? context.fetch(FetchDescriptor<WorkoutLog>(predicate: #Predicate { $0.programId == id }))) ?? []
        let done = logs.filter { $0.finishedAt != nil && !$0.isFreestyle }.map { (week: $0.weekNumber, position: $0.workoutPosition) }
        return program.resumeIndex(finished: done, includeOptional: plan.daysPerWeek >= 3)
    }

    /// Closes sessions left open from a program you have since left. Sets you logged are kept in your history;
    /// a session with nothing logged is removed. Open (no-program) workouts are left alone.
    @MainActor
    static func closeStaleSessions(in context: ModelContext, currentProgramId: String, now: Date = .now) {
        guard let logs = try? context.fetch(FetchDescriptor<WorkoutLog>()) else { return }
        var changed = false
        for log in logs where log.finishedAt == nil && !log.isFreestyle && log.programId != currentProgramId {
            if log.sets.isEmpty {
                context.delete(log)
            } else {
                log.finishedAt = log.sets.map(\.completedAt).max() ?? now
            }
            changed = true
        }
        if changed { try? context.save() }
    }
}

struct ChangeProgramView: View {
    @Environment(ContentStore.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.showTab) private var showTab
    @Query private var plans: [TrainingPlan]
    @Query private var profiles: [UserProfile]
    @Query(sort: \CustomProgram.createdAt) private var mine: [CustomProgram]
    @State private var chosen: Program?
    @State private var confirming = false
    @State private var oneRepMaxes: [String: Double] = [:]
    @State private var building: BuildRequest?
    @State private var deleting: CustomProgram?
    @State private var blocked: String?

    struct BuildRequest: Identifiable {
        let id = UUID()
        let draft: ProgramDraft
        let isNew: Bool
    }

    var body: some View {
        NavigationStack {
            Group {
                if let content = store.content, let plan = plans.first {
                    let all = content.catalogue(showDraft: AppConfig.showDraft)
                    let recs = profiles.first.map {
                        ProgramAdvisor.recommend(experience: $0.experience, daysPerWeek: plan.daysPerWeek, programs: all, goal: $0.goal)
                    } ?? []
                    let recIds = recs.map(\.programId)
                    let mineIds = Set(mine.map(\.programId))
                    List {
                        Group { // themed rows
                            Section {
                                ForEach(mine) { cp in
                                    if let p = content.program(cp.programId) {
                                        row(p, plan: plan, reason: nil)
                                            .swipeActions {
                                                Button("Delete", role: .destructive) {
                                                    if plan.programId == cp.programId {
                                                        blocked = "You're on this program now. Switch to another one first, then delete it."
                                                    } else { deleting = cp }
                                                }
                                                Button("Edit") { if let d = cp.draft { building = BuildRequest(draft: d, isNew: false) } }
                                                    .tint(Color.gold)
                                            }
                                    }
                                }
                                Button { building = BuildRequest(draft: ProgramDraft(), isNew: true) } label: {
                                    Label("Build a program", systemImage: "plus.circle")
                                }
                                .accessibilityIdentifier("buildProgram")
                            } header: { Text("Your programs") } footer: {
                                Text("Build your own, or press and hold any program below and choose Copy and edit. Swipe left on one of yours to edit or delete it.")
                            }
                            if !recs.isEmpty {
                                Section("Suggested for you") {
                                    ForEach(recs, id: \.programId) { rec in
                                        if let p = content.program(rec.programId) { row(p, plan: plan, reason: rec.reason) }
                                    }
                                }
                            }
                            Section("Other reviewed programs") {
                                ForEach(all.filter { !recIds.contains($0.id) && !mineIds.contains($0.id) }) { row($0, plan: plan, reason: nil) }
                            }
                        }
                        .listRowBackground(Color.surface)
                    }
                    .themedList()
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Change program")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(item: $building) { req in ProgramBuilderView(draft: req.draft, isNew: req.isNew) }
            .confirmationDialog("Delete this program?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible) {
                Button("Delete program", role: .destructive) {
                    if let d = deleting {
                        context.delete(d)
                        try? context.save()
                        if let all = try? context.fetch(FetchDescriptor<CustomProgram>()) { ProgramBuilderSync.refresh(all, store: store) }
                    }
                    deleting = nil
                }
            } message: { Text("Workouts you logged with it stay in your history.") }
            .alert("Can't delete it yet", isPresented: Binding(get: { blocked != nil }, set: { if !$0 { blocked = nil } })) {
                Button("OK") { blocked = nil }
            } message: { Text(blocked ?? "") }
            .sheet(item: $chosen) { program in
                let resume = plans.first.flatMap { plan in
                    ProgramSwitch.resumePoint(for: program, plan: plan, in: context)
                        .flatMap { i in program.session(at: i, includeOptional: plan.daysPerWeek >= 3).map { (index: i, week: $0.week.number) } }
                }
                SwitchConfirmSheet(program: program, oneRepMaxes: $oneRepMaxes, resumeWeek: resume?.week) { pickUp in
                    if let plan = plans.first {
                        ProgramSwitch.apply(plan, to: program, oneRepMaxes: oneRepMaxes, resumeAt: pickUp ? resume?.index : nil)
                        ProgramSwitch.closeStaleSessions(in: context, currentProgramId: program.id)
                        try? context.save()
                    }
                    chosen = nil
                    dismiss()
                    showTab(.today)
                }
            }
        }
    }

    private func row(_ p: Program, plan: TrainingPlan, reason: String?) -> some View {
        Button { chosen = p } label: {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.name).foregroundStyle(.primary)
                    Text("\(p.weeks.count) weeks · \(p.sessionsPerWeekText) sessions a week · about \(p.averageSessionMinutes) min")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let text = reason ?? p.description { Text(text).font(.footnote).foregroundStyle(.secondary) }
                    if let cov = p.equipmentCoverage[plan.equipmentProfileId], cov.swapped > 0 {
                        Text("\(cov.swapped) of \(cov.total) exercises swapped for your equipment").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if plan.programId == p.id { Label("Current", systemImage: "checkmark").labelStyle(.titleAndIcon).font(.caption).foregroundStyle(Color.gold) }
            }
        }
        .accessibilityIdentifier("switch-\(p.id)")
        .contextMenu {
            Button { building = BuildRequest(draft: ProgramDraft.copy(of: p, name: "\(p.name) (my copy)"), isNew: true) } label: {
                Label("Copy and edit", systemImage: "doc.on.doc")
            }
        }
    }
}

extension Program: @retroactive Hashable {
    public static func == (a: Program, b: Program) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

private struct SwitchConfirmSheet: View {
    let program: Program
    @Binding var oneRepMaxes: [String: Double]
    /// The week you'd pick up at, when you've used this program before.
    var resumeWeek: Int? = nil
    /// true = pick up where you left off, false = start at week 1.
    let onConfirm: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pickUp = true

    var body: some View {
        NavigationStack {
            Form {
                Group { // themed rows
                    Section {
                        Text(program.name).font(.title3.weight(.semibold))
                        if let week = resumeWeek {
                            Picker("Where to start", selection: $pickUp) {
                                Text("Pick up at week \(week)").tag(true)
                                Text("Start again at week 1").tag(false)
                            }
                            .pickerStyle(.inline)
                            .labelsHidden()
                            .accessibilityIdentifier("resumeChoice")
                            Text("You've used this program before. Everything you've logged so far is kept either way.")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Text("You'll start at week 1. Everything you've logged so far is kept.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if program.requiresOneRepMax {
                        Section {
                            ForEach(Strength.oneRepMaxLifts, id: \.id) { lift in
                                HStack {
                                    Text(lift.name)
                                    TextField("kg", value: Binding(get: { oneRepMaxes[lift.id] }, set: { oneRepMaxes[lift.id] = $0 }), format: .number)
                                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                    Text("kg").foregroundStyle(.secondary)
                                }
                            }
                        } header: { Text("Your best single lift (1RM)") } footer: {
                            Text("This program sets weights from a percentage of your 1RM. Leave a lift blank to test it in week 1, or keep the number you entered before.")
                        }
                    }
                    Section {
                        Button { onConfirm(resumeWeek != nil && pickUp) } label: {
                            Text("Switch to \(program.name)").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Color.night)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .accessibilityIdentifier("confirmSwitch")
                    } footer: {
                        Text("Tap the button to make the change. Closing this screen keeps your current program.")
                    }
                }
                .listRowBackground(Color.surface)
            }
            .navigationTitle("Switch program")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
