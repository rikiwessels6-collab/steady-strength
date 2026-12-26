import SwiftUI
import SwiftData
import SteadyCore

/// The week in one page: training, weight, and a few plain observations.
struct WeeklySummaryView: View {
    @Environment(ContentStore.self) private var store
    @Query private var logs: [WorkoutLog]
    @Query(sort: \CheckInEntry.date) private var checkIns: [CheckInEntry]
    @Query private var plans: [TrainingPlan]
    @Query private var profiles: [UserProfile]
    @Query private var cardio: [CardioSession]
    @State private var weeksBack = 0

    private var range: (start: Date, end: Date) { VolumeReport.weekRange(containing: .now, weeksBack: weeksBack) }

    private func facts() -> WeekFacts {
        let (start, end) = range
        let cal = Calendar.current
        var f = WeekFacts()
        f.goal = profiles.first?.goal
        f.plannedSessions = plans.first?.daysPerWeek ?? 0

        // Training
        let weekLogs = logs.filter { $0.startedAt >= start && $0.startedAt < end }
        f.sessions = weekLogs.filter { $0.finishedAt != nil }.count
        let weekSets = weekLogs.flatMap(\.sets)
        f.sets = weekSets.count
        f.volumeKg = weekSets.reduce(0) { $0 + $1.weight * Double($1.reps) }
        let weekCardio = cardio.filter { $0.date >= start && $0.date < end }
        f.cardioSessions = weekCardio.count
        f.cardioMinutes = weekCardio.reduce(0) { $0 + $1.minutes }

        // Records: a better top weight or estimated 1RM than anything before this week.
        let library = store.content?.library ?? [:]
        var names: [String] = []
        for id in Set(weekSets.map(\.exerciseId)) {
            let all = logs.flatMap(\.sets).filter { $0.exerciseId == id && $0.weight > 0 }
                .map { StatSet(date: $0.completedAt, weight: $0.weight, reps: $0.reps) }
            let before = ExerciseStats.sessions(all.filter { $0.date < start })
            guard !before.isEmpty else { continue }
            let during = ExerciseStats.sessions(all.filter { $0.date >= start && $0.date < end })
            let oldWeight = before.map(\.topWeight).max() ?? 0
            let oldOneRM = before.map(\.estimatedOneRepMax).max() ?? 0
            let better = during.contains { $0.topWeight > oldWeight || $0.estimatedOneRepMax > oldOneRM }
            if better, let name = library[id]?.name { names.append(name) }
        }
        f.records = Array(names.sorted().prefix(5))

        // Weight, from check-ins
        func average(_ from: Date, _ to: Date) -> Double? {
            let w = checkIns.filter { $0.date >= from && $0.date < to }.compactMap(\.weightKg)
            return w.isEmpty ? nil : w.reduce(0, +) / Double(w.count)
        }
        f.weightThisWeek = average(start, end)
        let prevStart = cal.date(byAdding: .weekOfYear, value: -1, to: start) ?? start
        f.weightPrevious = average(prevStart, start)
        return f
    }

    var body: some View {
        let f = facts()
        List {
            Group { // themed rows
                Section {
                    Picker("Week", selection: $weeksBack) {
                        Text("This week").tag(0)
                        Text("Last week").tag(1)
                        Text("2 weeks ago").tag(2)
                        Text("3 weeks ago").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("summaryWeek")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(range.start.formatted(.dateTime.day().month(.abbreviated))) to \(range.end.addingTimeInterval(-1).formatted(.dateTime.day().month(.abbreviated)))")
                            .font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(Color.gold)
                        Text(WeekSummary.headline(f)).font(.title2.weight(.bold))
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
                Section("Training") {
                    stat("Sessions", f.plannedSessions > 0 ? "\(f.sessions) of \(f.plannedSessions)" : "\(f.sessions)")
                    stat("Sets logged", "\(f.sets)")
                    stat("Volume lifted", f.volumeKg > 0 ? "\(Int(f.volumeKg.rounded()).formatted()) kg" : "-")
                    if f.cardioSessions > 0 { stat("Cardio", "\(f.cardioMinutes) min") }
                }
                if let w = f.weightThisWeek {
                    Section("Weight") { stat("Average weight", String(format: "%.1f kg", w)) }
                }
                Section {
                    ForEach(WeekSummary.notes(f), id: \.self) { Text($0).font(.callout) }
                } header: { Text("What stands out") } footer: {
                    Text("Observations from your own logs, not medical advice. One week is a small sample, so look for patterns over several weeks.")
                }
            }
            .listRowBackground(Color.surface)
        }
        .themedList()
        .navigationTitle("Weekly summary")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        LabeledContent(label) { Text(value).monospacedDigit() }
    }
}
