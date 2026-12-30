import SwiftUI

/// The day whose options are open in a sheet.
struct SwitchTarget: Identifiable {
    var id: Date { date }
    let date: Date
}

/// Everything a day could be instead: a different workout, a rest day, or a workout from another day.
struct DaySwitchView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let date: Date

    var body: some View {
        NavigationStack {
            List {
                if let day = store.switchableDay(on: date) {
                    if day.isWorkoutDay {
                        workoutDay(day)
                    } else {
                        restDay(day)
                    }
                    everyWeek
                } else {
                    Text("This day is done, so there's nothing left to switch.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Workout day

    @ViewBuilder private func workoutDay(_ day: DayPlan) -> some View {
        let planned = store.session(offset: day.sessionOffset ?? 0)
        let others = store.otherWorkouts(for: day)
        Section("Planned") {
            SwitchRow(title: planned.name, detail: "\(planned.focus) · ~\(planned.estimatedMinutes) min", symbol: "dumbbell.fill")
        }
        if !others.isEmpty {
            Section {
                ForEach(others) { choice in
                    option {
                        store.switchWorkout(on: day, with: choice)
                    } label: {
                        SwitchRow(title: choice.session.name,
                                  detail: "\(choice.session.focus) · ~\(choice.session.estimatedMinutes) min",
                                  symbol: "arrow.left.arrow.right", trailing: choice.date.map(shortDay))
                    }
                }
            } header: {
                Text("Do a different workout")
            } footer: {
                Text("The two workouts trade days, so nothing gets skipped.")
            }
        }
        Section {
            ForEach(nearbyDays.filter { !$0.isWorkoutDay }) { rest in
                option {
                    store.moveWorkout(from: date, to: rest.date)
                } label: {
                    SwitchRow(title: "Move it to \(longDay(rest.date))", symbol: "calendar")
                }
            }
            option {
                store.setWorkoutDay(false, on: date)
            } label: {
                SwitchRow(title: "Just rest", detail: "\(planned.name) waits for your next workout day", symbol: "leaf.fill",
                          color: Theme.recovery)
            }
        } header: {
            Text("Make it a rest day")
        }
    }

    // MARK: Rest day

    @ViewBuilder private func restDay(_ day: DayPlan) -> some View {
        let workoutDays = nearbyDays.filter { $0.isWorkoutDay }
        Section("Planned") {
            SwitchRow(title: "Rest day", detail: "Recovery: walk + mobility", symbol: "leaf.fill", color: Theme.recovery)
        }
        if !workoutDays.isEmpty {
            Section {
                ForEach(workoutDays) { other in
                    option {
                        store.moveWorkout(from: other.date, to: date)
                    } label: {
                        SwitchRow(title: "Move \(store.session(offset: other.sessionOffset ?? 0).name) here",
                                  detail: "\(Calendar.current.isDateInToday(other.date) ? "Today" : longDay(other.date)) becomes your rest day", symbol: "arrow.left.arrow.right")
                    }
                }
            } header: {
                Text("Trade with a workout day")
            }
        }
        Section {
            option {
                store.setWorkoutDay(true, on: date)
            } label: {
                SwitchRow(title: "Add a workout", detail: "\(nextInLine.name) moves up to \(longDay(date)), and the ones after it follow",
                          symbol: "plus")
            }
        } header: {
            Text("Keep your other days")
        }
    }

    /// The workout an extra training day would get.
    private var nextInLine: PlannedSession {
        store.session(offset: nearbyDays.filter { $0.sessionOffset != nil && $0.date < date }.count)
    }

    // MARK: Shared

    private var everyWeek: some View {
        Section {
            NavigationLink {
                EditorForm(title: "Schedule & reminders", onLeave: { store.scheduleChanged() }) {
                    ScheduleSection(schedule: $store.state.schedule)
                }
            } label: {
                Label("Change my days every week", systemImage: "repeat")
            }
        } footer: {
            Text("Everything above changes this week only.")
        }
    }

    /// The other days you can still switch, today through the next week.
    private var nearbyDays: [DayPlan] {
        store.upcomingDays(DayEditor.window).filter { !$0.isCompleted && !Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    private func option<Content: View>(_ action: @escaping () -> Void, @ViewBuilder label: () -> Content) -> some View {
        Button {
            action()
            Haptics.success()
            dismiss()
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }

    private func shortDay(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? "Today" : date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func longDay(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? "today" : date.formatted(.dateTime.weekday(.wide))
    }
}

private struct SwitchRow: View {
    let title: String
    var detail: String?
    let symbol: String
    var color: Color = Theme.accent
    var trailing: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                if let detail = detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let trailing = trailing {
                Text(trailing).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
