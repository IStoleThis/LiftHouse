import Combine
import SwiftUI

struct SetEntry: Equatable {
    var done: Bool
    var reps: Int
    var weightKg: Double?
}

struct WorkoutPlayerView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let session: PlannedSession

    @State private var entries: [String: SetEntry] = [:]
    @State private var startDate = Date()
    @State private var now = Date()
    @State private var restEnd: Date?
    @State private var restTotal = 0
    @State private var showFeedback = false
    @State private var pendingFeedback: Feedback?
    @State private var confirmQuit = false
    @State private var infoExercise: PlannedExercise?

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var units: UnitSystem { store.state.units }
    private var barKg: Double { store.state.equipment.barKg }

    private var workingSets: [PlannedSet] { session.allExercises.flatMap { $0.sets } }
    private var completedCount: Int { workingSets.filter { entries[$0.id]?.done == true }.count }
    private var coachMessage: String {
        let progress = Double(completedCount) / Double(max(workingSets.count, 1))
        if progress >= 1 { return "Outstanding work. You showed up and finished strong—take a moment to recover." }
        if progress >= 0.7 { return "You’re in the home stretch. Keep each rep controlled; quality beats rushing." }
        if progress >= 0.3 { return "Nice work. Stay steady, breathe, and focus on one good rep at a time." }
        return "You’ve got this. Start at a pace you can control, and make every rep count."
    }

    var body: some View {
        NavigationStack {
            List {
                overviewSection
                Section("Warm-up") {
                    ForEach(session.warmup, id: \.self) { line in
                        Label(line, systemImage: "figure.walk")
                            .font(.subheadline)
                    }
                }
                ForEach(session.blocks) { block in
                    blockSection(block)
                }
                if !session.skippedBlocks.isEmpty {
                    Section {
                        Text("Left out to fit your time: \(session.skippedBlocks.joined(separator: ", ")).")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Button {
                        showFeedback = true
                    } label: {
                        Label("Finish workout", systemImage: "flag.checkered")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .listRowBackground(Color.clear)
            }
            .listStyle(.insetGrouped)
            .navigationTitle(session.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { confirmQuit = true }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(session.name).font(.headline)
                        Text(clock(Int(now.timeIntervalSince(startDate))))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            markAllDone()
                        } label: {
                            Label("Mark all sets done", systemImage: "checkmark.circle")
                        }
                        Button {
                            showFeedback = true
                        } label: {
                            Label("Finish", systemImage: "flag.checkered")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if restEnd != nil {
                    restBar
                }
            }
            .onReceive(ticker) { date in
                tick(date)
            }
            .sheet(isPresented: $showFeedback, onDismiss: {
                if let feedback = pendingFeedback {
                    finish(feedback)
                }
            }) {
                FeedbackSheet(selection: $pendingFeedback, completed: completedCount, total: workingSets.count)
            }
            .sheet(item: $infoExercise) { exercise in
                ExerciseInfoSheet(exercise: exercise, units: units)
            }
            .confirmationDialog("Leave this workout?", isPresented: $confirmQuit, titleVisibility: .visible) {
                Button("Discard workout", role: .destructive) {
                    NotificationScheduler.cancelRestEnd()
                    dismiss()
                }
                Button("Keep going", role: .cancel) {}
            } message: {
                Text("Sets you've ticked off won't be saved.")
            }
        }
        .interactiveDismissDisabled()
    }

    // MARK: Sections

    private var overviewSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(session.focus).font(.headline)
                Label(coachMessage, systemImage: "sparkles")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
                Text(session.weekLabel).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TagChip(text: "~\(session.estimatedMinutes) min")
                    if session.isQuick { TagChip(text: "Quick version", color: Theme.protein) }
                    if session.isDeload { TagChip(text: "Deload", color: Theme.recovery) }
                    if session.isLightened { TagChip(text: "Lightened", color: Theme.recovery) }
                }
                ProgressView(value: Double(completedCount), total: Double(max(workingSets.count, 1)))
                    .padding(.top, 4)
                Text("\(completedCount) of \(workingSets.count) sets")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private func blockSection(_ block: WorkoutBlock) -> some View {
        Section {
            ForEach(Array(block.exercises.enumerated()), id: \.element.id) { index, exercise in
                ExerciseHeader(exercise: exercise, letter: letter(for: block, index: index), units: units) {
                    infoExercise = exercise
                }
                ForEach(exercise.warmups) { set in
                    row(set, exercise: exercise, block: block, index: index, isWarmup: true)
                }
                ForEach(exercise.sets) { set in
                    row(set, exercise: exercise, block: block, index: index, isWarmup: false)
                }
            }
        } header: {
            Text(block.title)
        } footer: {
            if let note = block.note {
                Text(note)
            }
        }
    }

    private func letter(for block: WorkoutBlock, index: Int) -> String? {
        guard block.exercises.count > 1 else { return nil }
        return index == 0 ? "A" : "B"
    }

    private func row(_ set: PlannedSet, exercise: PlannedExercise, block: WorkoutBlock, index: Int, isWarmup: Bool) -> some View {
        let entry = entries[set.id] ?? SetEntry(done: false, reps: set.seconds ?? set.reps, weightKg: set.weightKg)
        return SetRow(
            set: set,
            isWarmup: isWarmup,
            entry: entry,
            units: units,
            barKg: barKg,
            isBarbell: exercise.isBarbell,
            onToggle: { toggle(set, block: block, index: index, isWarmup: isWarmup) },
            onReps: { reps in
                var updated = entries[set.id] ?? entry
                updated.reps = reps
                entries[set.id] = updated
            }
        )
    }

    // MARK: Rest timer

    private var restBar: some View {
        let remaining = max(0, Int((restEnd ?? now).timeIntervalSince(now).rounded()))
        return HStack(spacing: 12) {
            Image(systemName: "timer")
                .font(.title3)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ProgressView(value: Double(max(0, restTotal - remaining)), total: Double(max(restTotal, 1)))
            }
            Text(clock(remaining))
                .font(.title2.weight(.bold).monospacedDigit())
            Button("+15") {
                if let end = restEnd {
                    restEnd = end.addingTimeInterval(15)
                    restTotal += 15
                    NotificationScheduler.scheduleRestEnd(after: Int(end.addingTimeInterval(15).timeIntervalSinceNow))
                }
            }
            .buttonStyle(.bordered)
            Button("Skip") {
                restEnd = nil
                NotificationScheduler.cancelRestEnd()
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private func startRest(_ seconds: Int) {
        guard seconds > 0 else { return }
        restTotal = seconds
        restEnd = Date().addingTimeInterval(TimeInterval(seconds))
        NotificationScheduler.scheduleRestEnd(after: seconds)
    }

    private func tick(_ date: Date) {
        now = date
        if let end = restEnd, date >= end {
            restEnd = nil
            NotificationScheduler.cancelRestEnd()
            Haptics.success()
        }
    }

    private func clock(_ seconds: Int) -> String {
        let value = max(0, seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    // MARK: Actions

    private func toggle(_ set: PlannedSet, block: WorkoutBlock, index: Int, isWarmup: Bool) {
        var entry = entries[set.id] ?? SetEntry(done: false, reps: set.seconds ?? set.reps, weightKg: set.weightKg)
        entry.done.toggle()
        entries[set.id] = entry
        Haptics.tap()
        guard entry.done, !isWarmup else { return }
        let isFirstOfPair = block.exercises.count > 1 && index < block.exercises.count - 1
        if block.kind == .finisher {
            if !isFirstOfPair { startRest(block.restSeconds) }
        } else if isFirstOfPair {
            startRest(15)
        } else {
            startRest(block.restSeconds)
        }
    }

    private func markAllDone() {
        for exercise in session.allExercises {
            for set in exercise.sets {
                var entry = entries[set.id] ?? SetEntry(done: false, reps: set.seconds ?? set.reps, weightKg: set.weightKg)
                entry.done = true
                entries[set.id] = entry
            }
        }
    }

    private func finish(_ feedback: Feedback) {
        var results: [SetResult] = []
        for exercise in session.allExercises {
            for set in exercise.sets {
                let target = set.seconds ?? set.reps
                let entry = entries[set.id]
                results.append(SetResult(setId: set.id, exerciseId: exercise.id, targetReps: target,
                                         reps: entry?.reps ?? target, weightKg: entry?.weightKg ?? set.weightKg,
                                         completed: entry?.done ?? false))
            }
        }
        NotificationScheduler.cancelRestEnd()
        store.finishWorkout(session: session, results: results, started: startDate, feedback: feedback)
        dismiss()
    }
}

private struct ExerciseHeader: View {
    let exercise: PlannedExercise
    let letter: String?
    let units: UnitSystem
    let onInfo: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let letter = letter {
                Text(letter)
                    .font(.caption.weight(.bold))
                    .frame(width: 22, height: 22)
                    .background(Theme.accent.opacity(0.15), in: Circle())
                    .foregroundStyle(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name).font(.headline)
                Text(ProgramEngine.setSummary(exercise, units: units))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let note = exercise.note {
                    Text(note).font(.caption).foregroundStyle(Theme.accent)
                }
            }
            Spacer()
            Button(action: onInfo) {
                Image(systemName: "info.circle")
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }
}

private struct SetRow: View {
    let set: PlannedSet
    let isWarmup: Bool
    let entry: SetEntry
    let units: UnitSystem
    let barKg: Double
    let isBarbell: Bool
    let onToggle: () -> Void
    let onReps: (Int) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: entry.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(entry.done ? (isWarmup ? Color.secondary : Theme.accent) : Color.secondary)
            }
            .buttonStyle(.borderless)
            VStack(alignment: .leading, spacing: 2) {
                Text(mainText)
                    .font(isWarmup ? .subheadline : .body.weight(.semibold))
                    .foregroundStyle(isWarmup ? Color.secondary : Color.primary)
                if let detail = detailText {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if set.isAmrap && !isWarmup {
                Stepper(value: Binding(get: { entry.reps }, set: { onReps($0) }), in: 0...50) {
                    Text("\(entry.reps)")
                        .font(.headline.monospacedDigit())
                        .frame(minWidth: 28, alignment: .trailing)
                }
                .fixedSize()
            }
        }
        .opacity(entry.done && !set.isAmrap ? 0.6 : 1)
    }

    private var mainText: String {
        var parts: [String] = []
        if let weight = set.weightKg { parts.append(Units.formatWeight(weight, units)) }
        if let seconds = set.seconds {
            parts.append("\(seconds) s")
        } else {
            parts.append("\(set.reps)\(set.isAmrap ? "+" : "") reps")
        }
        var text = parts.joined(separator: " × ")
        if set.perSide { text += " each side" }
        return text
    }

    private var detailText: String? {
        var bits: [String] = []
        if isWarmup {
            bits.append("Warm-up")
        } else if let note = set.note {
            bits.append(note)
        }
        if isBarbell, let weight = set.weightKg {
            bits.append(Units.plateDescription(totalKg: weight, barKg: barKg, system: units))
        }
        if set.isAmrap && !isWarmup {
            bits.append("Max reps: log what you got")
        }
        return bits.isEmpty ? nil : bits.joined(separator: " · ")
    }
}

private struct FeedbackSheet: View {
    @Binding var selection: Feedback?
    let completed: Int
    let total: Int
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("How did that feel?")
                    .font(.title2.weight(.bold))
                Text("\(completed) of \(total) sets done")
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Feedback.allCases) { feedback in
                        Button {
                            selection = feedback
                            dismiss()
                        } label: {
                            VStack(spacing: 6) {
                                Text(feedback.emoji).font(.largeTitle)
                                Text(feedback.title).font(.headline)
                            }
                            .frame(maxWidth: .infinity, minHeight: 92)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Your answer tunes what's next: two \"too much\" sessions in a row and the next one gets lighter.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not yet") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ExerciseInfoSheet: View {
    let exercise: PlannedExercise
    let units: UnitSystem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Today") {
                    Text(ProgramEngine.setSummary(exercise, units: units))
                }
                Section("Movement guide") {
                    ExerciseMotionGuide(exercise: exercise)
                        .frame(height: 150)
                    Text("Follow the cues below and move at a controlled pace. This is an illustrative guide, not live form tracking.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !exercise.cues.isEmpty {
                    Section("Form cues") {
                        ForEach(exercise.cues, id: \.self) { cue in
                            Label(cue, systemImage: "checkmark")
                        }
                    }
                }
                Section {
                    Text("Stop any set that causes sharp pain. Leave a rep or two in the tank on most sets, especially without a spotter.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}


private struct ExerciseMotionGuide: View {
    let exercise: PlannedExercise

    private var movement: (first: String, second: String) {
        let id = exercise.exerciseId
        if ["push_up", "incline_push_up", "ring_push_up", "feet_elevated_push_up", "bench_press", "floor_press", "pike_push_up"].contains(id) {
            return ("Lower with control", "Press the floor or weight away")
        }
        if ["pull_up", "chin_up", "pull_up_negative", "ring_row", "barbell_row", "kb_row"].contains(id) {
            return ("Reach long without swinging", "Pull elbows down and back")
        }
        if ["back_squat", "air_squat", "goblet_squat", "split_squat", "reverse_lunge", "reverse_lunge_bw"].contains(id) {
            return ("Sit down under control", "Drive through your feet to stand")
        }
        if ["deadlift", "romanian_deadlift", "kb_swing"].contains(id) {
            return ("Hinge at the hips", "Stand tall by driving your hips forward")
        }
        return ("Start in a stable position", "Move smoothly and return with control")
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: false)) { timeline in
            let phase = Int(timeline.date.timeIntervalSinceReferenceDate * 1.1) % 2
            VStack(spacing: 12) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 64, weight: .regular))
                    .foregroundStyle(Theme.accent)
                    .scaleEffect(phase == 0 ? 0.92 : 1.08)
                    .offset(y: phase == 0 ? 5 : -5)
                    .frame(maxWidth: .infinity)
                Text(phase == 0 ? movement.first : movement.second)
                    .font(.subheadline.weight(.semibold))
                    .contentTransition(.opacity)
                Text("Looping movement rhythm")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
