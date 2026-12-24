import SwiftUI

struct ProgramView: View {
    @EnvironmentObject private var store: AppStore
    @State private var confirmRestart = false

    var body: some View {
        NavigationStack {
            List {
                cycleSection
                Section("Next 7 days") {
                    ForEach(store.upcomingDays(7)) { day in
                        DayPlanRow(day: day)
                    }
                }
                if store.state.trainingMode == .strength {
                Section {
                    ForEach(Lift.allCases.filter { $0 != .row }) { lift in
                        HStack {
                            Text(lift.name)
                            Spacer()
                            Text(Units.formatWeight(Units.kilograms(fromDisplay: Units.roundDisplay(store.state.program.trainingMax(lift), system: store.units), store.units), store.units))
                                .font(.body.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Training maxes")
                } footer: {
                    Text("Your training max is 90% of your one-rep max. Working sets are percentages of it, and it goes up after every 4-week cycle based on your top sets.")
                }
                Section {
                    ForEach(BodyweightTest.allCases) { test in
                        HStack {
                            Text(test.name)
                            Spacer()
                            Text("about \(Int(store.state.program.working(test).rounded())) reps")
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Bodyweight levels")
                } footer: {
                    Text("Every completed session nudges these up; exercises get harder automatically (negatives → pull-ups → weighted).")
                }
                } // strength-only training maxes
                if store.state.trainingMode == .calisthenics {
                    Section("Calisthenics progression") {
                        ForEach(BodyweightTest.allCases) { test in
                            HStack {
                                Text(test.name)
                                Spacer()
                                Text("Level \(Int(store.state.program.working(test).rounded()))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                historySection
                Section {
                    NavigationLink {
                        StrengthEditor()
                    } label: {
                        Label("Re-test or edit your maxes", systemImage: "arrow.up.right.circle")
                    }
                    Button(role: .destructive) {
                        confirmRestart = true
                    } label: {
                        Label("Restart program at week 1", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("Program")
            .confirmationDialog("Restart the program?", isPresented: $confirmRestart, titleVisibility: .visible) {
                Button("Restart at week 1", role: .destructive) { store.restartProgram() }
            } message: {
                Text("Training maxes reset to 90% of your saved maxes. Your workout history stays.")
            }
        }
    }

    private var cycleSection: some View {
        let program = store.state.program
        return Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Cycle \(program.cycle)")
                    .font(.title2.weight(.bold))
                Text(ProgramEngine.weekLabel(program.week))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(1...4, id: \.self) { week in
                        Capsule()
                            .fill(week < program.week ? Theme.accent : (week == program.week ? Theme.accent.opacity(0.5) : Color(.tertiarySystemFill)))
                            .frame(height: 8)
                    }
                }
                Text("Weeks 1-3 build up, week 4 is an easy deload. \(store.daysPerWeek) sessions a week, about \(store.state.schedule.sessionMinutes) minutes each. If you miss a day, the plan waits for you instead of skipping ahead.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder private var historySection: some View {
        let logs = Array(store.state.logs.suffix(15).reversed())
        Section("Recent workouts") {
            if logs.isEmpty {
                Text("Finished workouts show up here.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(logs) { log in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(log.session.name + (log.session.isQuick ? " (quick)" : ""))
                                .font(.subheadline.weight(.medium))
                            Text("\(log.date.formatted(date: .abbreviated, time: .omitted)) · \(max(1, log.durationSeconds / 60)) min · \(log.completedSets) sets")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(log.feedback.emoji)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            store.deleteLog(log)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }
}

private struct DayPlanRow: View {
    @EnvironmentObject private var store: AppStore
    let day: DayPlan

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(day.date.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.caption.weight(.semibold))
                Text(day.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 52, alignment: .leading)
            if day.isCompleted {
                Label("Done", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.recovery)
            } else if let offset = day.sessionOffset {
                let session = store.session(offset: offset)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.name).font(.subheadline.weight(.semibold))
                    Text("\(session.focus) · ~\(session.estimatedMinutes) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Recovery: walk + mobility")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

struct StrengthEditor: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = StrengthProfile()
    @State private var loaded = false

    var body: some View {
        Form {
            LiftMaxesSection(strength: $draft, units: store.units)
            BodyweightSection(strength: $draft)
            Section {
                Button("Save and update my plan") {
                    store.updateStrength(draft)
                    dismiss()
                }
                .frame(maxWidth: .infinity)
            } footer: {
                Text("Saving resets your training maxes to 90% of these numbers and your bodyweight levels to these reps. Your place in the program stays the same.")
            }
        }
        .navigationTitle("Strength numbers")
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
        .onAppear {
            if !loaded {
                draft = store.state.strength
                loaded = true
            }
        }
    }
}
