import Foundation

/// Small deterministic RNG (SplitMix64) so a plan can be rebuilt from its seed.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct MealPlanInputs {
    var targets: NutritionTargets
    var goal: Goal
    var household: Household
    var prices: [String: Double]
    var weekStart: Date
    var seed: UInt64
}

/// A possible recipe for a meal slot, sized for you.
struct MealOption: Identifiable {
    var id: String { recipe.id }
    let recipe: Recipe
    let userServings: Double
    /// What you eat at this portion.
    let nutrition: Nutrition
    /// Cost for everyone at this meal (including leftovers it would feed).
    let cost: Double
}

enum MealPlanner {
    static let maxUses: [MealSlot: Int] = [.breakfast: 3, .lunch: 3, .dinner: 2, .snack: 4]

    static func inputsKey(targets: NutritionTargets, goal: Goal, household: Household) -> String {
        [
            String(Int(targets.calories)), String(Int(targets.protein)), goal.rawValue,
            String(household.adults), String(household.kids),
            household.shareBreakfast ? "B" : "-", household.shareLunch ? "L" : "-", household.shareDinner ? "D" : "-",
            household.leftoversForLunch ? "LO" : "-", household.includeSnack ? "S" : "-",
            String(Int(household.weeklyBudget))
        ].joined(separator: "|")
    }

    static func portion(recipeKcal: Double, targetKcal: Double, slot: MealSlot) -> Double {
        guard recipeKcal > 0 else { return 1 }
        let maxPortion = slot == .snack ? 2.0 : 3.0
        let raw = min(max(targetKcal / recipeKcal, 0.5), maxPortion)
        return (raw * 4).rounded() / 4
    }

    static func weeklyServingsEstimate(_ household: Household) -> Double {
        var perDay = 0.0
        for slot in [MealSlot.breakfast, .lunch, .dinner] {
            perDay += 1 + (household.shares(slot) ? household.otherServings : 0)
        }
        if household.includeSnack { perDay += 0.6 }
        return perDay * 7
    }

    /// How well a recipe fits a slot, before any randomness.
    static func score(_ recipe: Recipe, slot: MealSlot, target: SlotTarget, day: Int, db: FoodDatabase,
                      inputs: MealPlanInputs, usage: [String: Int], lastDay: [String: Int]) -> Double {
        let nutrition = db.nutrition(of: recipe)
        guard nutrition.kcal > 0 else { return -100 }
        let rawPortion = target.calories / nutrition.kcal
        let servings = portion(recipeKcal: nutrition.kcal, targetKcal: target.calories, slot: slot)
        let proteinFit = min(1.0, nutrition.protein * servings / max(target.protein, 1))

        var score = 3.0 * proteinFit
        score += recipe.goals.contains(inputs.goal) ? 1.5 : -1.0
        if rawPortion < 0.75 { score -= (0.75 - rawPortion) * 4 }
        if rawPortion > 1.75 { score -= (rawPortion - 1.75) * 2.5 }

        let budgetPerServing = max(0.5, inputs.household.weeklyBudget / weeklyServingsEstimate(inputs.household))
        let cost = db.costPerServing(of: recipe, overrides: inputs.prices)
        score -= max(0, cost / budgetPerServing - 0.85) * 2.0

        let used = usage[recipe.id] ?? 0
        score -= Double(used) * 1.6
        if let last = lastDay[recipe.id], day - last <= 1 { score -= 1.5 }

        if inputs.household.kids > 0 && inputs.household.shares(slot) && recipe.isKidFriendly { score += 0.5 }
        if slot == .lunch && recipe.tags.contains("meal-prep") { score += 0.3 }
        return score
    }

    // MARK: - Building

    static func makePlan(db: FoodDatabase, inputs: MealPlanInputs) -> MealPlan {
        var rng = SeededGenerator(seed: inputs.seed)
        let household = inputs.household
        let slotTargets = NutritionEngine.slotTargets(inputs.targets, includeSnack: household.includeSnack)
        var usage: [String: Int] = [:]
        var lastDay: [String: Int] = [:]
        var meals: [PlannedMeal] = []

        // Recipes that suit your goal come first; others only if variety caps run out.
        func choose(_ slot: MealSlot, day: Int, target: SlotTarget) -> Recipe? {
            let all = db.recipes(for: slot)
            let onGoal = all.filter { $0.goals.contains(inputs.goal) }
            for pool in [onGoal, all] {
                var best: Recipe?
                var bestScore = -Double.infinity
                for recipe in pool {
                    if (usage[recipe.id] ?? 0) >= (maxUses[slot] ?? 3) { continue }
                    let value = score(recipe, slot: slot, target: target, day: day, db: db, inputs: inputs,
                                      usage: usage, lastDay: lastDay) + Double.random(in: 0..<0.8, using: &rng)
                    if value > bestScore {
                        bestScore = value
                        best = recipe
                    }
                }
                if let best = best { return best }
            }
            return all.first
        }

        func add(_ recipe: Recipe, day: Int, slot: MealSlot, target: SlotTarget, leftovers: Bool = false) {
            let kcal = db.nutrition(of: recipe).kcal
            meals.append(PlannedMeal(
                id: "d\(day)-\(slot.rawValue)",
                day: day,
                slot: slot,
                recipeId: recipe.id,
                userServings: portion(recipeKcal: kcal, targetKcal: target.calories, slot: slot),
                householdServings: household.shares(slot) ? household.otherServings : 0,
                isLeftovers: leftovers
            ))
            if !leftovers { usage[recipe.id, default: 0] += 1 }
            lastDay[recipe.id] = day
        }

        // Dinners first so lunches can be last night's leftovers.
        var dinners: [Int: Recipe] = [:]
        if let target = slotTargets[.dinner] {
            for day in 0..<7 {
                if let recipe = choose(.dinner, day: day, target: target) {
                    dinners[day] = recipe
                    add(recipe, day: day, slot: .dinner, target: target)
                }
            }
        }

        for day in 0..<7 {
            if let target = slotTargets[.breakfast], let recipe = choose(.breakfast, day: day, target: target) {
                add(recipe, day: day, slot: .breakfast, target: target)
            }
            if let target = slotTargets[.lunch] {
                if household.leftoversForLunch, day > 0, let previous = dinners[day - 1] {
                    add(previous, day: day, slot: .lunch, target: target, leftovers: true)
                } else if let recipe = choose(.lunch, day: day, target: target) {
                    add(recipe, day: day, slot: .lunch, target: target)
                }
            }
            if household.includeSnack {
                let target = snackTarget(day: day, meals: meals, db: db, inputs: inputs)
                if target.calories >= 90, let recipe = choose(.snack, day: day, target: target) {
                    add(recipe, day: day, slot: .snack, target: target)
                }
            }
        }

        meals = fitBudget(meals, db: db, inputs: inputs)
        meals.sort { lhs, rhs in
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            let order = MealSlot.allCases
            return (order.firstIndex(of: lhs.slot) ?? 0) < (order.firstIndex(of: rhs.slot) ?? 0)
        }
        return MealPlan(weekStart: inputs.weekStart, meals: meals, seed: inputs.seed,
                        inputsKey: inputsKey(targets: inputs.targets, goal: inputs.goal, household: household))
    }

    /// The snack covers whatever calories and protein the day's meals left over.
    static func snackTarget(day: Int, meals: [PlannedMeal], db: FoodDatabase, inputs: MealPlanInputs) -> SlotTarget {
        let eaten = meals
            .filter { $0.day == day && $0.slot != .snack }
            .reduce(Nutrition()) { $0 + db.nutrition(ofRecipeId: $1.recipeId).scaled($1.userServings) }
        return SlotTarget(calories: inputs.targets.calories - eaten.kcal,
                          protein: max(inputs.targets.protein - eaten.protein, 10))
    }

    static func target(for meal: PlannedMeal, meals: [PlannedMeal], db: FoodDatabase, inputs: MealPlanInputs) -> SlotTarget {
        if meal.slot == .snack {
            let target = snackTarget(day: meal.day, meals: meals, db: db, inputs: inputs)
            return SlotTarget(calories: max(target.calories, 120), protein: target.protein)
        }
        let targets = NutritionEngine.slotTargets(inputs.targets, includeSnack: inputs.household.includeSnack)
        return targets[meal.slot] ?? SlotTarget(calories: inputs.targets.calories / 3, protein: inputs.targets.protein / 3)
    }

    // MARK: - Cost

    static func cost(of meal: PlannedMeal, db: FoodDatabase, prices: [String: Double]) -> Double {
        guard let recipe = db.recipe(meal.recipeId) else { return 0 }
        return db.costPerServing(of: recipe, overrides: prices) * meal.totalServings
    }

    static func weeklyCost(_ meals: [PlannedMeal], db: FoodDatabase, prices: [String: Double]) -> Double {
        meals.reduce(0) { $0 + cost(of: $1, db: db, prices: prices) }
    }

    private static func usageCounts(_ meals: [PlannedMeal]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for meal in meals where !meal.isLeftovers { counts[meal.recipeId, default: 0] += 1 }
        return counts
    }

    /// Swaps the most expensive meals for cheaper ones that still fit until the plan is under budget.
    /// A swap never trades away goal fit or protein: if the budget can't be met that way,
    /// the plan stays over budget and the app says so.
    private static func fitBudget(_ input: [PlannedMeal], db: FoodDatabase, inputs: MealPlanInputs) -> [PlannedMeal] {
        var meals = input
        let budget = inputs.household.weeklyBudget
        var total = weeklyCost(meals, db: db, prices: inputs.prices)
        var rounds = 0
        while total > budget && rounds < 80 {
            rounds += 1
            let usage = usageCounts(meals)
            var bestIndex: Int?
            var bestRecipe: Recipe?
            var bestValue = 0.0
            for (index, meal) in meals.enumerated() where !meal.isLeftovers {
                guard let current = db.recipe(meal.recipeId) else { continue }
                let target = self.target(for: meal, meals: meals, db: db, inputs: inputs)
                let linkedLunch = meals.firstIndex { $0.day == meal.day + 1 && $0.slot == .lunch && $0.isLeftovers && $0.recipeId == meal.recipeId && meal.slot == .dinner }
                let extraServings = linkedLunch.map { meals[$0].totalServings } ?? 0
                let currentCost = db.costPerServing(of: current, overrides: inputs.prices) * (meal.totalServings + extraServings)
                let currentScore = score(current, slot: meal.slot, target: target, day: meal.day, db: db, inputs: inputs,
                                         usage: [:], lastDay: [:])
                let proteinTarget = max(target.protein, 1)
                let currentFit = db.nutrition(of: current).protein * meal.userServings / proteinTarget
                let currentOnGoal = current.goals.contains(inputs.goal)
                for alternative in db.recipes(for: meal.slot) where alternative.id != current.id {
                    if (usage[alternative.id] ?? 0) >= (maxUses[meal.slot] ?? 3) { continue }
                    if currentOnGoal && !alternative.goals.contains(inputs.goal) { continue }
                    let altNutrition = db.nutrition(of: alternative)
                    let servings = portion(recipeKcal: altNutrition.kcal, targetKcal: target.calories, slot: meal.slot)
                    let altFit = altNutrition.protein * servings / proteinTarget
                    if altFit < min(0.8, currentFit) { continue }
                    let altCost = db.costPerServing(of: alternative, overrides: inputs.prices) * (servings + meal.householdServings + extraServings)
                    let saving = currentCost - altCost
                    guard saving > 0.25 else { continue }
                    let altScore = score(alternative, slot: meal.slot, target: target, day: meal.day, db: db, inputs: inputs,
                                         usage: [:], lastDay: [:])
                    guard altScore > currentScore - 2 else { continue }
                    let value = saving - max(0, currentScore - altScore) * 0.6
                    if value > bestValue {
                        bestValue = value
                        bestIndex = index
                        bestRecipe = alternative
                    }
                }
            }
            guard let index = bestIndex, let recipe = bestRecipe else { break }
            meals = replacing(index: index, with: recipe, in: meals, db: db, inputs: inputs)
            total = weeklyCost(meals, db: db, prices: inputs.prices)
        }
        return meals
    }

    private static func replacing(index: Int, with recipe: Recipe, in input: [PlannedMeal], db: FoodDatabase,
                                  inputs: MealPlanInputs) -> [PlannedMeal] {
        var meals = input
        let old = meals[index]
        let target = self.target(for: old, meals: meals, db: db, inputs: inputs)
        let kcal = db.nutrition(of: recipe).kcal
        meals[index].recipeId = recipe.id
        meals[index].userServings = portion(recipeKcal: kcal, targetKcal: target.calories, slot: old.slot)
        meals[index].isLeftovers = false
        if old.slot == .dinner,
           let lunchIndex = meals.firstIndex(where: { $0.day == old.day + 1 && $0.slot == .lunch && $0.isLeftovers && $0.recipeId == old.recipeId }) {
            let lunchTarget = self.target(for: meals[lunchIndex], meals: meals, db: db, inputs: inputs)
            meals[lunchIndex].recipeId = recipe.id
            meals[lunchIndex].userServings = portion(recipeKcal: kcal, targetKcal: lunchTarget.calories, slot: .lunch)
        }
        return meals
    }

    // MARK: - Editing

    static func options(for mealId: String, in plan: MealPlan, db: FoodDatabase, inputs: MealPlanInputs) -> [MealOption] {
        guard let meal = plan.meal(id: mealId) else { return [] }
        let target = self.target(for: meal, meals: plan.meals, db: db, inputs: inputs)
        let usage = usageCounts(plan.meals)
        let linked = plan.leftoverLunch(after: meal).map { $0.totalServings } ?? 0
        let scored: [(MealOption, Double)] = db.recipes(for: meal.slot)
            .filter { $0.id != meal.recipeId }
            .map { recipe in
                let nutrition = db.nutrition(of: recipe)
                let servings = portion(recipeKcal: nutrition.kcal, targetKcal: target.calories, slot: meal.slot)
                let cost = db.costPerServing(of: recipe, overrides: inputs.prices) * (servings + meal.householdServings + linked)
                let option = MealOption(recipe: recipe, userServings: servings, nutrition: nutrition.scaled(servings), cost: cost)
                let value = score(recipe, slot: meal.slot, target: target, day: meal.day, db: db, inputs: inputs,
                                  usage: usage, lastDay: [:])
                return (option, value)
            }
        return scored.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    static func replace(mealId: String, with recipeId: String, in plan: MealPlan, db: FoodDatabase, inputs: MealPlanInputs) -> MealPlan {
        guard let index = plan.meals.firstIndex(where: { $0.id == mealId }), let recipe = db.recipe(recipeId) else { return plan }
        var updated = plan
        updated.meals = replacing(index: index, with: recipe, in: plan.meals, db: db, inputs: inputs)
        return updated
    }

    /// What you eat on a given day of the plan.
    static func dayNutrition(_ plan: MealPlan, day: Int, db: FoodDatabase) -> Nutrition {
        plan.meals(onDay: day).reduce(Nutrition()) { $0 + db.nutrition(ofRecipeId: $1.recipeId).scaled($1.userServings) }
    }
}
