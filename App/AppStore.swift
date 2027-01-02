import Combine
import Foundation
import SwiftUI

struct WeekDayStatus: Identifiable {
    var id: Date { date }
    let date: Date
    let isWorkoutDay: Bool
    let trained: Bool
    let isToday: Bool
    let recoveryDone: Bool
    let isPast: Bool
}

struct WorkoutSummary: Identifiable {
    let id = UUID()
    let title: String
    let messages: [String]
}

/// A workout you could do on a day instead of the planned one.
struct WorkoutChoice: Identifiable {
    var id: Int { place }
    /// Its place in line now (0 = the next workout).
    let place: Int
    let session: PlannedSession
    /// The day it's planned for now.
    let date: Date?
}

/// Owns the app state, persists it, and exposes everything views need.
final class AppStore: ObservableObject {
    @Published var state: AppState
    @Published var workoutSummary: WorkoutSummary?

    /// Bundled ingredients and recipes plus the ones you added.
    private(set) var foods: FoodDatabase
    private let catalog: FoodDatabase
    private let fileURL: URL
    private var cancellables = Set<AnyCancellable>()
    private var calendar: Calendar { Calendar.current }

    init() {
        let bundled = FoodDatabase.bundled()
        let url = AppStore.storageURL()
        let saved = AppStore.load(from: url)
        catalog = bundled
        foods = bundled.adding(ingredients: saved.customIngredients, recipes: saved.customRecipes)
        fileURL = url
        state = saved
        $state
            .dropFirst()
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.saveNow() }
            .store(in: &cancellables)
        if LaunchOptions.isDemo && !state.onboarded {
            seedDemo()
        }
    }

    /// Sample data for the simulator screenshots in CI.
    private func seedDemo() {
        var demo = AppState()
        demo.profile.name = "Alex"
        demo.profile.age = 32
        demo.profile.heightCm = Units.centimeters(feet: 5, inches: 10)
        demo.profile.weightKg = Units.kilograms(fromDisplay: 186, .imperial)
        demo.profile.goal = .cut
        let maxes: [(Lift, Double)] = [(.squat, 245), (.bench, 185), (.deadlift, 295), (.overheadPress, 115), (.row, 155)]
        for (lift, pounds) in maxes {
            demo.strength.setOneRepMax(Units.kilograms(fromDisplay: pounds, .imperial), for: lift)
        }
        demo.strength.setReps(8, for: .pullUps)
        demo.strength.setReps(30, for: .pushUps)
        demo.strength.setReps(35, for: .sitUps)
        demo.strength.setReps(50, for: .squats)
        demo.household.adults = 1
        demo.household.kids = 2
        demo.household.weeklyBudget = 210
        demo.schedule.remindersOn = false
        demo.schedule.shoppingReminderOn = false
        demo.program = ProgramEngine.startProgram(strength: demo.strength, bodyWeightKg: demo.profile.weightKg,
                                                  equipment: demo.equipment)
        let today = calendar.startOfDay(for: Date())
        for (index, pounds) in [191.0, 190.2, 189.4, 188.6, 187.8, 186.8, 186.0].enumerated() {
            let date = calendar.date(byAdding: .day, value: (index - 6) * 5, to: today) ?? today
            demo.weightLog.append(WeightEntry(date: date, kg: Units.kilograms(fromDisplay: pounds, .imperial)))
        }
        demo.onboarded = true
        let (chili, avocado) = AppStore.demoRecipe()
        demo.customIngredients = [avocado]
        demo.customRecipes = [chili]
        state = demo
        refreshFoods()
        for daysAgo in [6, 4, 2] {
            let planned = self.session(offset: 0)
            var results: [SetResult] = []
            for exercise in planned.allExercises {
                for set in exercise.sets {
                    let target = set.seconds ?? set.reps
                    results.append(SetResult(setId: set.id, exerciseId: exercise.id, targetReps: target,
                                             reps: set.isAmrap ? set.reps + 2 : target, weightKg: set.weightKg, completed: true))
                }
            }
            let date = calendar.date(byAdding: .hour, value: 18, to: calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today) ?? today
            let log = SessionLog(id: UUID(), date: date, durationSeconds: 1740, feedback: .good, session: planned, results: results)
            var program = state.program
            ProgramEngine.apply(log: log, to: &program, context: programContext)
            state.program = program
            state.logs.append(log)
        }
        ensureMealPlan(force: true)
        replaceMeal("d\(todayPlanIndex ?? 0)-dinner", with: chili.id)
        saveNow()
    }

    private static func demoRecipe() -> (CustomRecipe, CustomIngredient) {
        var avocado = CustomIngredient()
        avocado.name = "Avocado"
        avocado.aisle = .produce
        avocado.measure(by: .piece, system: .imperial)
        avocado.price = 1.19
        (avocado.kcal, avocado.protein, avocado.carbs, avocado.fat) = (240, 3, 13, 22)
        var chili = CustomRecipe()
        chili.name = "Mom's turkey chili"
        chili.slots = [.lunch, .dinner]
        chili.servings = 4
        chili.minutes = 45
        chili.items = [
            CustomRecipeItem(ingredientId: "ground_turkey", amount: 1.5, unit: .lb),
            CustomRecipeItem(ingredientId: "black_beans", amount: 2, unit: .cup),
            CustomRecipeItem(ingredientId: "crushed_tomatoes", amount: 3, unit: .cup),
            CustomRecipeItem(ingredientId: "onion", amount: 1, unit: .count),
            CustomRecipeItem(ingredientId: "chili_powder", amount: 2, unit: .tbsp),
            CustomRecipeItem(ingredientId: avocado.id, amount: 1, unit: .count)
        ]
        chili.steps = ["Brown the turkey with the diced onion.", "Stir in the chili powder, beans and tomatoes.",
                       "Simmer 25 minutes and top with avocado."]
        return (chili, avocado)
    }

    // MARK: - Persistence

    private static func storageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("lifthouse-state.json")
    }

    private static func load(from url: URL) -> AppState {
        guard let data = try? Data(contentsOf: url) else { return AppState() }
        if let state = try? JSONDecoder().decode(AppState.self, from: data) { return state }
        let backup = url.deletingLastPathComponent().appendingPathComponent("lifthouse-state.unreadable.json")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: url, to: backup)
        return AppState()
    }

    func saveNow() {
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("LiftHouse: save failed: \(error)")
        }
    }

    // MARK: - Derived values

    var units: UnitSystem { state.units }
    var targets: NutritionTargets { NutritionEngine.targets(for: state.profile) }
    var daysPerWeek: Int { state.sessionsPerWeek }

    var programContext: ProgramContext {
        ProgramContext(equipment: state.equipment, goal: state.profile.goal, units: state.units,
                       sessionMinutes: state.schedule.sessionMinutes, daysPerWeek: daysPerWeek,
                       workoutSplit: state.schedule.selectedSplit)
    }

    /// The upcoming session `offset` workouts from now (0 = the next one).
    func session(offset: Int = 0, quick: Bool = false) -> PlannedSession {
        var program = state.program
        if offset > 0 { program.lightenNext = false }
        let position = ProgramEngine.position(of: state.program, offset: offset, sessionsPerWeek: daysPerWeek)
        if state.trainingMode == .calisthenics {
            return CalisthenicsProgramEngine.makeSession(position: position, program: program,
                                                         equipment: state.equipment, minutes: quick ? 15 : state.schedule.sessionMinutes,
                                                         quick: quick, split: state.schedule.selectedSplit, daysPerWeek: daysPerWeek)
        }
        return ProgramEngine.makeSession(position: position, program: program, context: programContext, quick: quick)
    }

    var didTrainToday: Bool { ScheduleEngine.didTrain(on: Date(), logs: state.logs, calendar: calendar) }

    var isWorkoutDayToday: Bool {
        ScheduleEngine.isWorkoutDay(Date(), schedule: state.schedule, overrides: state.dayOverrides, calendar: calendar)
    }

    /// The program position of the first workout you haven't done.
    var programPosition: ProgramPosition {
        SessionQueue.earliest(state.program, sessionsPerWeek: daysPerWeek)
    }

    func upcomingDays(_ count: Int) -> [DayPlan] {
        DayEditor.upcomingDays(state, count: count, now: Date(), calendar: calendar)
    }

    /// The next scheduled workout day that hasn't happened yet (today counts if not trained).
    var nextWorkoutDay: Date? {
        upcomingDays(14).first { $0.sessionOffset != nil }?.date
    }

    func relativeDayText(_ date: Date) -> String {
        if calendar.isDateInToday(date) { return "today" }
        if calendar.isDateInTomorrow(date) { return "tomorrow" }
        return date.formatted(.dateTime.weekday(.wide))
    }

    var weekProgress: (done: Int, planned: Int) {
        ScheduleEngine.weekProgress(logs: state.logs, schedule: state.schedule, overrides: state.dayOverrides,
                                    now: Date(), calendar: calendar)
    }

    var weekStreak: Int {
        ScheduleEngine.weekStreak(logs: state.logs, schedule: state.schedule, overrides: state.dayOverrides,
                                  now: Date(), calendar: calendar)
    }

    var currentWeekDays: [WeekDayStatus] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: Date()) else { return [] }
        let today = calendar.startOfDay(for: Date())
        return (0..<7).compactMap { offset -> WeekDayStatus? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: interval.start) else { return nil }
            return WeekDayStatus(
                date: date,
                isWorkoutDay: ScheduleEngine.isWorkoutDay(date, schedule: state.schedule, overrides: state.dayOverrides, calendar: calendar),
                trained: ScheduleEngine.didTrain(on: date, logs: state.logs, calendar: calendar),
                isToday: calendar.isDateInToday(date),
                recoveryDone: state.recoveryDone.contains { calendar.isDate($0, inSameDayAs: date) },
                isPast: date < today
            )
        }
    }

    var isRecoveryDoneToday: Bool {
        state.recoveryDone.contains { calendar.isDateInToday($0) }
    }

    // MARK: - Onboarding & settings

    func completeOnboarding() {
        state.program = ProgramEngine.startProgram(strength: state.strength, bodyWeightKg: state.profile.weightKg,
                                                   equipment: state.equipment)
        if state.weightLog.isEmpty {
            state.weightLog.append(WeightEntry(date: Date(), kg: state.profile.weightKg))
        }
        state.onboarded = true
        ensureMealPlan(force: true)
        saveNow()
        if state.schedule.remindersOn || state.schedule.shoppingReminderOn {
            NotificationScheduler.requestAuthorization { [weak self] _ in
                self?.rescheduleNotifications()
            }
        }
    }

    func updateStrength(_ strength: StrengthProfile) {
        state.strength = strength
        var program = state.program
        ProgramEngine.refreshMaxes(&program, strength: strength, bodyWeightKg: state.profile.weightKg, equipment: state.equipment)
        state.program = program
        rescheduleNotifications()
    }

    func restartProgram() {
        state.program = ProgramEngine.startProgram(strength: state.strength, bodyWeightKg: state.profile.weightKg,
                                                   equipment: state.equipment)
        rescheduleNotifications()
    }

    /// Call after schedule edits: keeps the program position valid and refreshes reminders.
    func scheduleChanged() {
        var program = state.program
        SessionQueue.fitToWeek(&program, sessionsPerWeek: daysPerWeek)
        state.program = program
        if state.schedule.remindersOn || state.schedule.shoppingReminderOn {
            NotificationScheduler.requestAuthorization { [weak self] _ in
                self?.rescheduleNotifications()
            }
        } else {
            rescheduleNotifications()
        }
    }

    func settingsChanged() {
        rescheduleNotifications()
    }

    func resetAll() {
        NotificationScheduler.replaceScheduled(with: [])
        state = AppState()
        refreshFoods()
        saveNow()
    }

    // MARK: - Switching workouts and rest days

    /// The day `date` falls on if you can still switch it: within the next week and not trained yet.
    func switchableDay(on date: Date) -> DayPlan? {
        upcomingDays(DayEditor.window).first { calendar.isDate($0.date, inSameDayAs: date) && !$0.isCompleted }
    }

    /// The other workouts `day` could have, each with the day it would trade places with.
    func otherWorkouts(for day: DayPlan) -> [WorkoutChoice] {
        guard let place = day.sessionOffset else { return [] }
        let sessions = (0...(place + daysPerWeek * 2)).map { session(offset: $0) }
        let days = upcomingDays(42)
        return SessionQueue.alternatives(to: place, names: sessions.map { $0.name }).map { other in
            WorkoutChoice(place: other, session: sessions[other], date: days.first { $0.sessionOffset == other }?.date)
        }
    }

    /// Trades the workout on `day` with another one in line.
    func switchWorkout(on day: DayPlan, with choice: WorkoutChoice) {
        guard let place = day.sessionOffset else { return }
        var program = state.program
        SessionQueue.swap(place, choice.place, in: &program, sessionsPerWeek: daysPerWeek)
        state.program = program
        rescheduleNotifications()
    }

    /// Trades a workout day with a rest day.
    func moveWorkout(from: Date, to: Date) {
        var updated = state
        DayEditor.moveWorkout(from: from, to: to, in: &updated, now: Date(), calendar: calendar)
        state = updated
        rescheduleNotifications()
    }

    /// Makes one day a workout or a rest day without touching the weekly schedule.
    func setWorkoutDay(_ isWorkout: Bool, on date: Date) {
        var updated = state
        DayEditor.setWorkoutDay(isWorkout, on: date, in: &updated, calendar: calendar)
        state = updated
        rescheduleNotifications()
    }

    // MARK: - Workouts

    func finishWorkout(session: PlannedSession, results: [SetResult], started: Date, feedback: Feedback) {
        let duration = max(0, Int(Date().timeIntervalSince(started)))
        let log = SessionLog(id: UUID(), date: Date(), durationSeconds: duration, feedback: feedback,
                             session: session, results: results)
        var program = state.program
        let messages = state.trainingMode == .calisthenics
            ? CalisthenicsProgramEngine.apply(log: log, to: &program, sessionsPerWeek: daysPerWeek)
            : ProgramEngine.apply(log: log, to: &program, context: programContext)
        state.program = program
        state.logs.append(log)
        let minutes = max(1, duration / 60)
        let line = "\(log.completedSets) of \(results.count) sets in \(minutes) min."
        let summary = WorkoutSummary(title: "\(session.name) done 💪", messages: [line] + messages)
        // Wait for the workout screen to finish closing before showing the summary.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.workoutSummary = summary
        }
        rescheduleNotifications()
        saveNow()
    }

    func deleteLog(_ log: SessionLog) {
        state.logs.removeAll { $0.id == log.id }
    }

    func toggleRecoveryDone() {
        let today = calendar.startOfDay(for: Date())
        if let index = state.recoveryDone.firstIndex(where: { calendar.isDate($0, inSameDayAs: today) }) {
            state.recoveryDone.remove(at: index)
        } else {
            state.recoveryDone.append(today)
        }
        let cutoff = today.addingTimeInterval(-60 * 60 * 24 * 90)
        state.recoveryDone.removeAll { $0 < cutoff }
        rescheduleNotifications()
    }

    func logWeight(_ kg: Double, date: Date = Date()) {
        guard kg > 0 else { return }
        state.weightLog.append(WeightEntry(date: date, kg: kg))
        state.weightLog.sort { $0.date < $1.date }
        if let latest = state.weightLog.last { state.profile.weightKg = latest.kg }
    }

    func deleteWeight(_ entry: WeightEntry) {
        state.weightLog.removeAll { $0.id == entry.id }
        if let latest = state.weightLog.last { state.profile.weightKg = latest.kg }
    }

    // MARK: - Meal plan

    var planWeekStart: Date {
        ScheduleEngine.planWeekStart(for: Date(), startWeekday: state.schedule.shoppingWeekday, calendar: calendar)
    }

    var mealPlanInputs: MealPlanInputs {
        MealPlanInputs(targets: targets, goal: state.profile.goal, household: state.household,
                       prices: state.priceOverrides, weekStart: state.mealPlan?.weekStart ?? planWeekStart,
                       seed: state.mealPlan?.seed ?? 1)
    }

    var isMealPlanStale: Bool {
        guard let plan = state.mealPlan else { return true }
        return plan.inputsKey != MealPlanner.inputsKey(targets: targets, goal: state.profile.goal, household: state.household)
    }

    /// Makes sure there's a plan for the current week (new week = new plan and fresh list).
    func ensureMealPlan(force: Bool = false) {
        let start = planWeekStart
        if !force, let plan = state.mealPlan, calendar.isDate(plan.weekStart, inSameDayAs: start) { return }
        buildPlan(weekStart: start, seed: UInt64(max(1, Int(start.timeIntervalSince1970))))
    }

    /// Plans this week again. With `keepingPicks`, meals you chose yourself stay where they are.
    func rebuildMealPlan(keepingPicks: Bool) {
        buildPlan(weekStart: planWeekStart, seed: UInt64.random(in: 1...UInt64.max), keepingPicks: keepingPicks)
    }

    /// Whether this week's plan has meals you chose yourself.
    var hasPickedMeals: Bool { state.mealPlan?.meals.contains { $0.isPicked } ?? false }

    private func buildPlan(weekStart: Date, seed: UInt64, keepingPicks: Bool = false) {
        var inputs = mealPlanInputs
        inputs.weekStart = weekStart
        inputs.seed = seed
        let current = state.mealPlan.flatMap { calendar.isDate($0.weekStart, inSameDayAs: weekStart) ? $0 : nil }
        if current == nil { state.cookedMealIDs = []; state.purchasedGroceryIDs = [] }
        state.mealPlan = MealPlanner.makePlan(db: foods, inputs: inputs, keepingPicksFrom: keepingPicks ? current : nil,
                                               excludingRecipeIDs: state.archivedRecipeIDs, feedback: state.recipeFeedback)
        state.shoppingChecked = []
        state.shoppingHave = []
    }

    var todayPlanIndex: Int? {
        guard let plan = state.mealPlan else { return nil }
        return ScheduleEngine.dayIndex(of: Date(), inWeekStarting: plan.weekStart, calendar: calendar)
    }

    var todaysMeals: [PlannedMeal] {
        guard let plan = state.mealPlan, let index = todayPlanIndex else { return [] }
        return plan.meals(onDay: index)
    }

    func planDate(day: Int) -> Date {
        let start = state.mealPlan?.weekStart ?? planWeekStart
        return calendar.date(byAdding: .day, value: day, to: start) ?? start
    }

    /// Recipes a meal could be instead, best fit first. `anySlot` includes ones meant for other meals.
    func mealOptions(for mealId: String, anySlot: Bool = false) -> [MealOption] {
        guard let plan = state.mealPlan else { return [] }
        return MealPlanner.options(for: mealId, in: plan, db: foods, inputs: mealPlanInputs, anySlot: anySlot)
    }

    func replaceMeal(_ mealId: String, with recipeId: String) {
        guard let plan = state.mealPlan else { return }
        state.mealPlan = MealPlanner.replace(mealId: mealId, with: recipeId, in: plan, db: foods, inputs: mealPlanInputs)
        rescheduleNotifications()
    }

    func mealTime(for slot: MealSlot) -> Date {
        let minutes = state.mealTimes[slot.rawValue] ?? 1080
        return Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? Date()
    }

    func setMealTime(_ date: Date, for slot: MealSlot) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        state.mealTimes[slot.rawValue] = (parts.hour ?? 18) * 60 + (parts.minute ?? 0)
        NotificationScheduler.requestAuthorization { [weak self] _ in self?.rescheduleNotifications() }
    }

    func isMealCooked(_ mealID: String) -> Bool { state.cookedMealIDs.contains(mealID) }

    func markMealCooked(_ meal: PlannedMeal, liked: Bool) {
        guard !state.cookedMealIDs.contains(meal.id), let recipe = foods.recipe(meal.recipeId) else { return }
        state.cookedMealIDs.insert(meal.id)
        if liked {
            state.recipeFeedback[recipe.id, default: 0] = min(10, state.recipeFeedback[recipe.id, default: 0] + 1)
            state.archivedRecipeIDs.remove(recipe.id)
        } else {
            state.archivedRecipeIDs.insert(recipe.id)
            state.recipeFeedback[recipe.id] = -10
        }
        if !meal.isLeftovers {
            for line in recipe.items {
                let leftoverServings = state.mealPlan?.leftoverLunch(after: meal)?.totalServings ?? 0
                let amount = line.qty * (meal.totalServings + leftoverServings)
                guard let index = state.pantryItems.firstIndex(where: { $0.ingredientId == line.id }) else { continue }
                state.pantryItems[index].quantity = max(0, state.pantryItems[index].quantity - amount)
            }
            state.pantryItems.removeAll { $0.ingredientId != nil && $0.quantity <= 0.0001 }
        }
        rescheduleNotifications()
    }

    func markPurchased(_ id: String) {
        guard !state.shoppingChecked.contains(id), !state.purchasedGroceryIDs.contains(id),
              let item = shoppingList.items.first(where: { $0.id == id }) else { return }
        if item.isStaple && !state.stapleNeeds.contains(id) { return }
        if !item.isStaple && state.shoppingHave.contains(id) { return }
        let unit = item.ingredient.unit.rawValue
        if let index = state.pantryItems.firstIndex(where: { $0.ingredientId == id }) {
            state.pantryItems[index].quantity += item.buyAmount
        } else {
            state.pantryItems.append(PantryItem(ingredientId: id, name: item.ingredient.name,
                quantity: item.buyAmount, unit: unit, expiresOn: nil))
        }
        state.shoppingChecked.insert(id)
        state.purchasedGroceryIDs.insert(id)
    }

    func markAllPurchased() {
        let ids = shoppingList.items.map(\.id)
        for id in ids { markPurchased(id) }
    }

    /// Adds a recipe to a specific day and meal slot, replacing that slot's current meal.
    func addRecipeToWeek(_ recipeId: String, day: Int, slot: MealSlot) {
        guard (0..<7).contains(day), let recipe = foods.recipe(recipeId), var plan = state.mealPlan else { return }
        let id = "d\(day)-\(slot.rawValue)"
        if plan.meal(id: id) != nil {
            state.mealPlan = MealPlanner.replace(mealId: id, with: recipeId, in: plan, db: foods, inputs: mealPlanInputs)
            return
        }
        let target = NutritionEngine.slotTargets(targets, includeSnack: state.household.includeSnack)[slot]
            ?? SlotTarget(calories: targets.calories / 3, protein: targets.protein / 3)
        plan.meals.append(PlannedMeal(
            id: id, day: day, slot: slot, recipeId: recipeId,
            userServings: MealPlanner.portion(recipeKcal: foods.nutrition(of: recipe).kcal,
                                               targetKcal: target.calories, slot: slot),
            householdServings: state.household.shares(slot) ? state.household.otherServings : 0,
            isLeftovers: false, picked: true
        ))
        state.mealPlan = plan
    }

    // MARK: - Pantry

    var pantryRestockCandidates: [PantryItem] {
        state.pantryItems.filter { $0.needsRestock && !$0.isExpired }
            .sorted { ($0.estimatedDaysRemaining ?? .infinity) < ($1.estimatedDaysRemaining ?? .infinity) }
    }

    func markPantryRestocked(_ id: UUID) {
        guard let index = state.pantryItems.firstIndex(where: { $0.id == id }) else { return }
        let item = state.pantryItems[index]
        let replenished = item.packageSize ?? max(item.weeklyUsage ?? item.quantity, item.quantity) * 2
        state.pantryItems[index].quantity = max(replenished, item.weeklyUsage ?? 0)
        state.pantryItems[index].expiresOn = nil
    }

    var pantryItemsByExpiry: [PantryItem] {
        state.pantryItems.sorted {
            switch ($0.expiresOn, $1.expiresOn) {
            case let (a?, b?): return a < b
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        }
    }

    func savePantryItem(_ item: PantryItem) {
        guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              item.quantity.isFinite, item.quantity > 0 else { return }
        if let index = state.pantryItems.firstIndex(where: { $0.id == item.id }) {
            state.pantryItems[index] = item
        } else {
            state.pantryItems.append(item)
        }
    }

    func deletePantryItem(_ id: UUID) {
        state.pantryItems.removeAll { $0.id == id }
    }

    /// Fraction of a recipe's ingredient lines already covered by the pantry for one serving.
    func pantryCoverage(for recipe: Recipe) -> Double {
        guard !recipe.items.isEmpty else { return 0 }
        let covered = recipe.items.filter { line in
            guard let item = state.pantryItems.first(where: { $0.ingredientId == line.id }) else { return false }
            return item.quantity >= line.qty
        }.count
        return Double(covered) / Double(recipe.items.count)
    }

    func pantryExpiringMatches(for recipe: Recipe) -> Int {
        recipe.items.filter { line in
            state.pantryItems.contains { $0.ingredientId == line.id && $0.expiresSoon && !$0.isExpired }
        }.count
    }

    /// Uses one recipe for this meal and the same meal on every later day of the week.
    func replaceMeals(from meal: PlannedMeal, with recipeId: String) {
        guard let plan = state.mealPlan else { return }
        state.mealPlan = MealPlanner.replaceAll(meal.slot, from: meal.day, with: recipeId, in: plan, db: foods, inputs: mealPlanInputs)
    }

    /// The same meal on other days, from today on, that `mealId` can trade places with.
    func tradePartners(for mealId: String) -> [PlannedMeal] {
        guard let plan = state.mealPlan else { return [] }
        return MealPlanner.tradePartners(for: mealId, from: todayPlanIndex ?? 0, in: plan)
    }

    func tradeMeals(_ mealId: String, with otherId: String) {
        guard let plan = state.mealPlan else { return }
        state.mealPlan = MealPlanner.trade(mealId, with: otherId, in: plan, db: foods, inputs: mealPlanInputs)
    }

    func mealCost(_ meal: PlannedMeal) -> Double {
        MealPlanner.cost(of: meal, db: foods, prices: state.priceOverrides)
    }

    var weeklyFoodCost: Double {
        guard let plan = state.mealPlan else { return 0 }
        return MealPlanner.weeklyCost(plan.meals, db: foods, prices: state.priceOverrides)
    }

    /// False when a planned recipe has something nobody has priced, so the real total is higher.
    var isWeeklyCostKnown: Bool {
        (state.mealPlan?.meals ?? []).allSatisfy { meal in
            foods.recipe(meal.recipeId).map { foods.isCostKnown($0, overrides: state.priceOverrides) } ?? true
        }
    }

    /// "$4.20", "$4.20+" when an ingredient has no price yet, or "no price yet" when nothing does.
    func costText(_ cost: Double, for recipe: Recipe?) -> String {
        guard let recipe = recipe, !foods.isCostKnown(recipe, overrides: state.priceOverrides) else { return Units.money(cost) }
        return cost >= 0.005 ? "\(Units.money(cost))+" : "no price yet"
    }

    // MARK: - Your recipes

    private func refreshFoods() {
        foods = catalog.adding(ingredients: state.customIngredients, recipes: state.customRecipes)
    }

    func customRecipe(_ id: String) -> CustomRecipe? { state.customRecipes.first { $0.id == id } }
    func customIngredient(_ id: String) -> CustomIngredient? { state.customIngredients.first { $0.id == id } }

    /// Adds or updates one of your recipes.
    func saveRecipe(_ recipe: CustomRecipe) {
        if let index = state.customRecipes.firstIndex(where: { $0.id == recipe.id }) {
            state.customRecipes[index] = recipe
        } else {
            state.customRecipes.append(recipe)
        }
        refreshFoods()
        resizePortions(of: [recipe])
        saveNow()
    }

    /// Deletes one of your recipes. Meals planned with it get the next best fit.
    func deleteRecipe(_ id: String) {
        if let plan = state.mealPlan {
            state.mealPlan = MealPlanner.removeRecipe(id, from: plan, db: foods, inputs: mealPlanInputs)
        }
        state.customRecipes.removeAll { $0.id == id }
        refreshFoods()
        saveNow()
    }

    func saveIngredient(_ ingredient: CustomIngredient) {
        if let index = state.customIngredients.firstIndex(where: { $0.id == ingredient.id }) {
            state.customIngredients[index] = ingredient
        } else {
            state.customIngredients.append(ingredient)
        }
        // The price just entered replaces one set on the Grocery prices screen.
        state.priceOverrides[ingredient.id] = nil
        refreshFoods()
        resizePortions(of: recipes(using: ingredient.id))
        saveNow()
    }

    /// Your recipes that contain an ingredient.
    func recipes(using ingredientId: String) -> [CustomRecipe] {
        state.customRecipes.filter { recipe in recipe.items.contains { $0.ingredientId == ingredientId } }
    }

    /// Deletes an ingredient you added, unless a recipe still needs it.
    func deleteIngredient(_ id: String) {
        guard recipes(using: id).isEmpty else { return }
        state.customIngredients.removeAll { $0.id == id }
        state.priceOverrides[id] = nil
        refreshFoods()
        saveNow()
    }

    /// Keeps your portions on target after a recipe's nutrition changed.
    private func resizePortions(of recipes: [CustomRecipe]) {
        guard var plan = state.mealPlan else { return }
        for recipe in recipes {
            plan = MealPlanner.resize(recipeId: recipe.id, in: plan, db: foods, inputs: mealPlanInputs)
        }
        state.mealPlan = plan
    }

    // MARK: - Groceries

    var shoppingList: ShoppingList {
        guard let plan = state.mealPlan else { return ShoppingList(items: []) }
        return ShoppingListBuilder.build(plan: plan, db: foods, prices: state.priceOverrides)
    }

    var remainingGroceryCount: Int {
        shoppingList.items.filter { item in
            if item.isStaple { return state.stapleNeeds.contains(item.id) && !state.shoppingChecked.contains(item.id) }
            return !state.shoppingChecked.contains(item.id) && !state.shoppingHave.contains(item.id)
        }.count
    }

    func toggleChecked(_ id: String) {
        if state.shoppingChecked.contains(id) { state.shoppingChecked.remove(id) } else { state.shoppingChecked.insert(id) }
    }

    func toggleHave(_ id: String) {
        if state.shoppingHave.contains(id) { state.shoppingHave.remove(id) } else { state.shoppingHave.insert(id) }
    }

    func toggleStapleNeed(_ id: String) {
        if state.stapleNeeds.contains(id) { state.stapleNeeds.remove(id) } else { state.stapleNeeds.insert(id) }
    }

    func price(for ingredient: Ingredient) -> Double {
        foods.price(of: ingredient, overrides: state.priceOverrides)
    }

    func setPrice(_ price: Double, for ingredient: Ingredient) {
        if abs(price - ingredient.defaultPrice) < 0.001 {
            state.priceOverrides[ingredient.id] = nil
        } else {
            state.priceOverrides[ingredient.id] = max(0, price)
        }
    }

    // MARK: - App lifecycle

    func refreshOnForeground() {
        guard state.onboarded else { return }
        ensureMealPlan()
        var tidied = state
        DayEditor.prune(&tidied, now: Date(), calendar: calendar)
        if tidied != state { state = tidied }
        if let days = ScheduleEngine.daysSinceLastWorkout(logs: state.logs, now: Date(), calendar: calendar),
           days >= 10, !state.program.lightenNext {
            // Coming back after a break: ease in instead of picking up where you left off.
            state.program.lightenNext = true
        }
        rescheduleNotifications()
    }

    // MARK: - Reminders

    func rescheduleNotifications() {
        guard state.onboarded else { return }
        NotificationScheduler.replaceScheduled(with: buildReminders())
    }

    private func buildReminders() -> [NotificationScheduler.Reminder] {
        var reminders: [NotificationScheduler.Reminder] = []
        let schedule = state.schedule
        let now = Date()
        let dayFormat = DateFormatter()
        dayFormat.dateFormat = "yyyyMMdd"

        if schedule.remindersOn {
            for day in upcomingDays(30) where !day.isCompleted {
                var components = calendar.dateComponents([.year, .month, .day], from: day.date)
                components.hour = schedule.reminderHour
                components.minute = schedule.reminderMinute
                guard let fire = calendar.date(from: components), fire > now else { continue }
                let id = NotificationScheduler.prefix + "day." + dayFormat.string(from: day.date)
                if let offset = day.sessionOffset {
                    let upcoming = session(offset: offset)
                    reminders.append(.init(
                        id: id, components: components, title: "Time to train 💪",
                        body: "\(upcoming.name): \(upcoming.focus), about \(upcoming.estimatedMinutes) min. Short on time? The quick version still counts."))
                } else if schedule.restDayReminders {
                    if calendar.isDateInToday(day.date) && isRecoveryDoneToday { continue }
                    reminders.append(.init(
                        id: id, components: components, title: "Recovery day 🌿",
                        body: "A 10-minute walk and 5 minutes of stretching keeps you fresh for the next workout."))
                }
            }
        }

        if let plan = state.mealPlan {
            for meal in plan.meals where !state.cookedMealIDs.contains(meal.id) {
                let minuteOfDay = state.mealTimes[meal.slot.rawValue] ?? 1080
                guard let recipe = foods.recipe(meal.recipeId) else { continue }
                let mealDate = calendar.date(byAdding: .day, value: meal.day, to: plan.weekStart) ?? plan.weekStart
                let eatingTime = calendar.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: mealDate) ?? mealDate
                if !meal.isLeftovers {
                    let cookTime = calendar.date(byAdding: .minute, value: -max(0, recipe.minutes), to: eatingTime) ?? eatingTime
                    if cookTime > now {
                        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: cookTime)
                        reminders.append(.init(id: NotificationScheduler.prefix + "cook." + meal.id, components: parts,
                            title: "Time to start cooking 🍳", body: "Start \(recipe.name) now for your \(meal.slot.title.lowercased()) at \(eatingTime.formatted(date: .omitted, time: .shortened))."))
                    }
                }
                let feedbackTime = calendar.date(byAdding: .minute, value: 30, to: eatingTime) ?? eatingTime
                if feedbackTime > now {
                    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: feedbackTime)
                    reminders.append(.init(id: NotificationScheduler.prefix + "feedback." + meal.id, components: parts,
                        title: "How was your meal?", body: "Open LiftHouse to mark \(recipe.name) cooked and rate it."))
                }
            }
        }

        if schedule.shoppingReminderOn {
            let today = calendar.startOfDay(for: now)
            for offset in 0..<35 {
                guard let date = calendar.date(byAdding: .day, value: offset, to: today),
                      calendar.component(.weekday, from: date) == schedule.shoppingWeekday else { continue }
                var components = calendar.dateComponents([.year, .month, .day], from: date)
                components.hour = 9
                components.minute = 0
                guard let fire = calendar.date(from: components), fire > now else { continue }
                reminders.append(.init(
                    id: NotificationScheduler.prefix + "shop." + dayFormat.string(from: date),
                    components: components, title: "New week of meals 🛒",
                    body: "Your meal plan and grocery list are ready. Budget: \(Units.moneyRounded(state.household.weeklyBudget))."))
            }
        }
        return reminders
    }
}
