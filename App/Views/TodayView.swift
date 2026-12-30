import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var store: AppStore
    var selectTab: (Int) -> Void

    @State private var quick = false
    @State private var activeSession: PlannedSession?
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var switching: SwitchTarget?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    WeekStripCard(selectedDate: $selectedDate)
                    selectedDayCard
                    TodayMealsCard(selectTab: selectTab)
                    TipCard()
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(greeting)
            .fullScreenCover(item: $activeSession) { session in
                WorkoutPlayerView(session: session)
                    .environmentObject(store)
            }
            .sheet(item: $switching) { target in
                DaySwitchView(date: target.date)
                    .environmentObject(store)
            }
            .onAppear {
                if LaunchOptions.openWorkout && activeSession == nil {
                    activeSession = store.session()
                }
            }
            .alert(item: $store.workoutSummary) { summary in
                Alert(title: Text(summary.title), message: Text(summary.messages.joined(separator: "\n\n")),
                      dismissButton: .default(Text("Nice")))
            }
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let name = store.state.profile.name.trimmingCharacters(in: .whitespaces)
        let part = hour < 12 ? "Good morning" : (hour < 17 ? "Good afternoon" : "Good evening")
        return name.isEmpty ? part : "\(part), \(name)"
    }

    @ViewBuilder private var selectedDayCard: some View {
        let calendar = Calendar.current
        let isToday = calendar.isDateInToday(selectedDate)
        let loggedSession = store.state.logs.first { calendar.isDate($0.date, inSameDayAs: selectedDate) }?.session
        let dayPlan = store.upcomingDays(21).first { calendar.isDate($0.date, inSameDayAs: selectedDate) }
        let plannedSession = dayPlan?.sessionOffset.map { store.session(offset: $0, quick: quick) }
        let canSwitch = store.switchableDay(on: selectedDate) != nil

        if let session = loggedSession {
            Card {
                Label("Workout completed", systemImage: "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(Theme.recovery)
                Text(session.name).font(.title2.weight(.bold))
                Text(session.focus).font(.subheadline).foregroundStyle(.secondary)
                Text("Completed on \(selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(session.allExercises) { exercise in
                    HStack {
                        Text(exercise.name).font(.subheadline)
                        Spacer()
                        Text(ProgramEngine.setSummary(exercise, units: store.units))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        } else if let session = plannedSession {
            SessionPreviewCard(session: session, quick: $quick, units: store.units,
                               heading: isToday ? "Today's workout" : selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()),
                               onSwitch: canSwitch ? { switching = SwitchTarget(date: selectedDate) } : nil) {
                activeSession = session
            }
        } else if dayPlan?.isWorkoutDay == false {
            Card {
                Eyebrow(text: isToday ? "Recovery day" : "Rest day", color: Theme.recovery)
                Text("A day to recover").font(.title3.weight(.bold))
                Text("No scheduled workout for this day. Rest and recovery are part of the plan.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if canSwitch {
                    Button {
                        switching = SwitchTarget(date: selectedDate)
                    } label: {
                        Label("Switch to a workout", systemImage: "arrow.left.arrow.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        } else {
            Card {
                Eyebrow(text: selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                Text("No workout scheduled").font(.title3.weight(.bold))
                Text("There isn't a planned or recorded workout for this day.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct WeekStripCard: View {
    @EnvironmentObject private var store: AppStore
    @Binding var selectedDate: Date

    var body: some View {
        let progress = store.weekProgress
        Card {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("This week").font(.caption).foregroundStyle(.secondary)
                    Text("\(progress.done) of \(progress.planned) workouts").font(.headline)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Week streak").font(.caption).foregroundStyle(.secondary)
                    Label("\(store.weekStreak)", systemImage: "flame.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                }
            }
            HStack(spacing: 6) {
                ForEach(store.currentWeekDays) { day in
                    Button {
                        selectedDate = Calendar.current.startOfDay(for: day.date)
                    } label: {
                        DayDot(day: day, isSelected: Calendar.current.isDate(day.date, inSameDayAs: selectedDate))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Tap a day to see its workout or switch it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct DayDot: View {
    let day: WeekDayStatus
    var isSelected: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            Text(day.date.formatted(.dateTime.weekday(.narrow)))
                .font(.caption2.weight(day.isToday ? .bold : .regular))
                .foregroundStyle(day.isToday ? Theme.accent : Color.secondary)
            ZStack {
                Circle()
                    .fill(fill)
                    .frame(width: 30, height: 30)
                if day.trained {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                } else if day.recoveryDone {
                    Image(systemName: "leaf.fill").font(.caption2).foregroundStyle(.white)
                } else if day.isWorkoutDay {
                    Image(systemName: "dumbbell.fill").font(.caption2).foregroundStyle(day.isPast ? Color.secondary : Theme.accent)
                }
            }
            .overlay(Circle().stroke(isSelected ? Theme.accent : Color.clear, lineWidth: isSelected ? 3 : 0))
            .overlay(Circle().stroke(day.isToday && !isSelected ? Theme.accent.opacity(0.55) : Color.clear, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
    }

    private var fill: Color {
        if day.trained { return Theme.accent }
        if day.recoveryDone { return Theme.recovery }
        return Color(.tertiarySystemFill)
    }
}

struct SessionPreviewCard: View {
    let session: PlannedSession
    @Binding var quick: Bool
    let units: UnitSystem
    var heading: String = "Today's workout"
    var onSwitch: (() -> Void)?
    let onStart: () -> Void

    var body: some View {
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: heading)
                    Text(session.name).font(.title2.weight(.bold))
                    Text(session.focus).font(.subheadline).foregroundStyle(.secondary)
                    Text(session.weekLabel).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(spacing: 0) {
                    Text("\(session.estimatedMinutes)").font(.title.weight(.bold)).monospacedDigit()
                    Text("min").font(.caption).foregroundStyle(.secondary)
                }
            }
            if session.isLightened {
                Label("Dialed back about 10% so you recover", systemImage: "leaf.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.recovery)
            }
            Divider()
            ForEach(session.allExercises) { exercise in
                HStack(alignment: .firstTextBaseline) {
                    Text(exercise.name).font(.subheadline.weight(.medium))
                    Spacer(minLength: 12)
                    Text(ProgramEngine.setSummary(exercise, units: units))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            }
            Toggle(isOn: $quick) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Short on time?").font(.subheadline.weight(.medium))
                    Text("Quick version: main lift + one superset, about 15 min").font(.caption).foregroundStyle(.secondary)
                }
            }
            Button(action: onStart) {
                Label(quick ? "Start quick workout" : "Start workout", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            if let onSwitch = onSwitch {
                Button(action: onSwitch) {
                    Label("Switch workout or rest", systemImage: "arrow.left.arrow.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
    }
}

struct RecoveryCard: View {
    @EnvironmentObject private var store: AppStore
    @Binding var quick: Bool
    let onTrain: () -> Void

    var body: some View {
        let done = store.isRecoveryDoneToday
        let next = store.session()
        Card {
            Eyebrow(text: "Recovery day", color: Theme.recovery)
            Text("Move a little, recover a lot").font(.title3.weight(.bold))
            Text("About 15 minutes. Rest days are part of the plan: they're why the weights keep going up.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(ProgramEngine.recoveryPlan(equipment: store.state.equipment)) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(Theme.recovery).padding(.top, 6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name).font(.subheadline.weight(.medium))
                        Text(item.detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Button {
                store.toggleRecoveryDone()
                Haptics.success()
            } label: {
                Label(done ? "Recovery done" : "Mark recovery done", systemImage: done ? "checkmark.seal.fill" : "checkmark.seal")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.recovery)
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next workout").font(.caption).foregroundStyle(.secondary)
                    Text(nextText(next)).font(.subheadline.weight(.medium))
                }
                Spacer()
                Button("Train today", action: onTrain)
                    .buttonStyle(.bordered)
            }
            Toggle("Quick version if I train today", isOn: $quick)
                .font(.footnote)
        }
    }

    private func nextText(_ session: PlannedSession) -> String {
        guard let date = store.nextWorkoutDay else { return session.name }
        return "\(session.name) · \(store.relativeDayText(date))"
    }
}

struct DoneTodayCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let next = store.session()
        Card {
            Label("Workout done", systemImage: "checkmark.circle.fill")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.recovery)
            Text("Nice work. Recovery starts now: hit your protein and get some sleep.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let date = store.upcomingDays(14).first(where: { $0.sessionOffset == 0 })?.date {
                Text("Next up: \(next.name) (\(next.focus)) \(store.relativeDayText(date)).")
                    .font(.subheadline.weight(.medium))
            }
        }
    }
}

struct TodayMealsCard: View {
    @EnvironmentObject private var store: AppStore
    var selectTab: (Int) -> Void
    @State private var switching: PlannedMeal?

    var body: some View {
        let targets = store.targets
        let meals = store.todaysMeals
        Card {
            HStack {
                Eyebrow(text: "Today's food", color: Theme.protein)
                Spacer()
                Button("Meal plan") { selectTab(2) }
                    .font(.footnote.weight(.semibold))
            }
            HStack {
                MacroStat(value: Units.grouped(Int(targets.calories)), label: "kcal")
                MacroStat(value: "\(Int(targets.protein)) g", label: "protein", color: Theme.protein)
                MacroStat(value: "\(Int(targets.carbs)) g", label: "carbs", color: Theme.carbs)
                MacroStat(value: "\(Int(targets.fat)) g", label: "fat", color: Theme.fat)
            }
            if meals.isEmpty {
                Text("Your meal plan appears here.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(meals) { meal in
                    HStack(spacing: 4) {
                        NavigationLink {
                            RecipeDetailView(recipeId: meal.recipeId, mealId: meal.id)
                        } label: {
                            TodayMealRow(meal: meal)
                        }
                        .buttonStyle(.plain)
                        SwitchButton(label: "Switch \(meal.slot.title.lowercased())") { switching = meal }
                    }
                }
            }
        }
        .sheet(item: $switching) { meal in
            MealOptionsView(mealId: meal.id)
                .environmentObject(store)
        }
    }
}

private struct TodayMealRow: View {
    @EnvironmentObject private var store: AppStore
    let meal: PlannedMeal

    var body: some View {
        let nutrition = store.foods.nutrition(ofRecipeId: meal.recipeId).scaled(meal.userServings)
        HStack(spacing: 12) {
            Image(systemName: meal.slot.symbol)
                .foregroundStyle(Theme.accent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.foods.recipe(meal.recipeId)?.name ?? "Meal")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text("\(meal.slot.title) · \(Int(nutrition.kcal)) kcal · \(Int(nutrition.protein)) g protein")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

struct TipCard: View {
    private static let tips = [
        "Never miss twice. One missed workout is noise; two in a row starts a new habit.",
        "No time? Do the quick version. A short workout beats a skipped one.",
        "Deload week is lighter on purpose. It's how you keep progressing for months.",
        "Hit your protein first; the rest of the day's food can flex.",
        "Leave a rep or two in the tank on most sets. Grinding to failure slows recovery.",
        "Sleep is the cheapest performance enhancer there is. Aim for 7-9 hours.",
        "Batch-cook on your shopping day: an hour of prep saves the whole week."
    ]

    var body: some View {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        Card {
            Eyebrow(text: "Coach's tip", color: .secondary)
            Text(TipCard.tips[day % TipCard.tips.count])
                .font(.subheadline)
        }
    }
}
