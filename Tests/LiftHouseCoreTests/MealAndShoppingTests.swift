import XCTest
@testable import LiftHouseCore

final class FoodDatabaseTests: XCTestCase {
    func testCatalogLoadsAndCoversEverySlot() {
        let db = Fixture.db
        XCTAssertGreaterThanOrEqual(db.ingredients.count, 50)
        for slot in MealSlot.allCases {
            XCTAssertGreaterThanOrEqual(db.recipes(for: slot).count, 6, slot.rawValue)
        }
        for recipe in db.recipes {
            let nutrition = db.nutrition(of: recipe)
            XCTAssertGreaterThan(nutrition.kcal, 100, recipe.id)
            XCTAssertLessThan(nutrition.kcal, 900, recipe.id)
            XCTAssertGreaterThan(nutrition.protein, 8, recipe.id)
            XCTAssertGreaterThan(db.costPerServing(of: recipe, overrides: [:]), 0, recipe.id)
            XCTAssertFalse(recipe.steps.isEmpty, recipe.id)
        }
    }

    func testPriceOverrideChangesCost() {
        let db = Fixture.db
        let recipe = db.recipe("eggs_toast_banana")!
        let base = db.costPerServing(of: recipe, overrides: [:])
        let pricier = db.costPerServing(of: recipe, overrides: ["egg": 6.00])
        XCTAssertEqual(pricier - base, (6.00 - 2.30) / 12 * 3, accuracy: 0.001)
    }
}

final class MealPlannerTests: XCTestCase {
    private func inputs(goal: Goal = .maintain, adults: Int = 1, kids: Int = 2, budget: Double = 400,
                        leftovers: Bool = false, snack: Bool = true, seed: UInt64 = 42) -> MealPlanInputs {
        var household = Household()
        household.adults = adults
        household.kids = kids
        household.weeklyBudget = budget
        household.leftoversForLunch = leftovers
        household.includeSnack = snack
        return MealPlanInputs(targets: NutritionEngine.targets(for: Fixture.profile(goal: goal)), goal: goal,
                              household: household, prices: [:], weekStart: Fixture.date(2026, 12, 20, hour: 0), seed: seed)
    }

    func testPlanShapeAndPortions() {
        let input = inputs()
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        XCTAssertEqual(plan.meals.filter { $0.slot != .snack }.count, 21)
        let others = 1 + 2 * 0.6
        for meal in plan.meals {
            let recipe = Fixture.db.recipe(meal.recipeId)
            XCTAssertNotNil(recipe)
            XCTAssertTrue(recipe?.slots.contains(meal.slot) ?? false || meal.isLeftovers, meal.id)
            XCTAssertGreaterThanOrEqual(meal.userServings, 0.5)
            XCTAssertLessThanOrEqual(meal.userServings, 3.0)
            XCTAssertEqual(meal.householdServings, meal.slot == .snack ? 0 : others, accuracy: 0.0001)
        }
    }

    func testDailyCaloriesTrackTheTarget() {
        for goal in Goal.allCases {
            let input = inputs(goal: goal)
            let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
            for day in 0..<7 {
                let eaten = MealPlanner.dayNutrition(plan, day: day, db: Fixture.db)
                XCTAssertEqual(eaten.kcal, input.targets.calories, accuracy: input.targets.calories * 0.2, "\(goal) day \(day)")
                XCTAssertGreaterThan(eaten.protein, input.targets.protein * 0.7, "\(goal) day \(day)")
            }
        }
    }

    func testSameSeedSamePlan() {
        let first = MealPlanner.makePlan(db: Fixture.db, inputs: inputs(seed: 7))
        let second = MealPlanner.makePlan(db: Fixture.db, inputs: inputs(seed: 7))
        XCTAssertEqual(first, second)
    }

    func testVarietyCaps() {
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: inputs())
        var dinners: [String: Int] = [:]
        for meal in plan.meals where meal.slot == .dinner { dinners[meal.recipeId, default: 0] += 1 }
        XCTAssertLessThanOrEqual(dinners.values.max() ?? 0, 2)
    }

    func testLeftoverLunches() {
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: inputs(leftovers: true))
        for day in 1..<7 {
            let lunch = plan.meals.first { $0.day == day && $0.slot == .lunch }
            let dinner = plan.meals.first { $0.day == day - 1 && $0.slot == .dinner }
            XCTAssertEqual(lunch?.isLeftovers, true)
            XCTAssertEqual(lunch?.recipeId, dinner?.recipeId)
        }
    }

    func testTighterBudgetCostsLess() {
        let loose = MealPlanner.makePlan(db: Fixture.db, inputs: inputs(budget: 500))
        let tight = MealPlanner.makePlan(db: Fixture.db, inputs: inputs(budget: 90))
        let looseCost = MealPlanner.weeklyCost(loose.meals, db: Fixture.db, prices: [:])
        let tightCost = MealPlanner.weeklyCost(tight.meals, db: Fixture.db, prices: [:])
        XCTAssertLessThan(tightCost, looseCost)
    }

    func testTightBudgetNeverTradesAwayTheGoal() {
        let input = inputs(goal: .cut, budget: 120)
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        for meal in plan.meals where meal.slot != .snack && !meal.isLeftovers {
            let recipe = Fixture.db.recipe(meal.recipeId)!
            XCTAssertTrue(recipe.goals.contains(.cut), "\(meal.id): \(recipe.id)")
        }
        for day in 0..<7 {
            let eaten = MealPlanner.dayNutrition(plan, day: day, db: Fixture.db)
            XCTAssertGreaterThan(eaten.protein, input.targets.protein * 0.8, "day \(day)")
        }
    }

    func testSoloPlanFitsAModestBudget() {
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: inputs(adults: 0, kids: 0, budget: 80))
        XCTAssertLessThanOrEqual(MealPlanner.weeklyCost(plan.meals, db: Fixture.db, prices: [:]), 80)
    }

    func testReplacingADinnerUpdatesItsLeftovers() {
        let input = inputs(leftovers: true)
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        let dinner = plan.meals.first { $0.day == 2 && $0.slot == .dinner }!
        let options = MealPlanner.options(for: dinner.id, in: plan, db: Fixture.db, inputs: input)
        XCTAssertFalse(options.isEmpty)
        let pick = options.last!.recipe.id
        let updated = MealPlanner.replace(mealId: dinner.id, with: pick, in: plan, db: Fixture.db, inputs: input)
        XCTAssertEqual(updated.meal(id: dinner.id)?.recipeId, pick)
        let lunch = updated.meals.first { $0.day == 3 && $0.slot == .lunch }
        XCTAssertEqual(lunch?.recipeId, pick)
        XCTAssertEqual(lunch?.isLeftovers, true)
    }

    func testInputsKeyChangesWithHousehold() {
        let targets = NutritionEngine.targets(for: Fixture.profile())
        var household = Household()
        let first = MealPlanner.inputsKey(targets: targets, goal: .maintain, household: household)
        household.kids = 1
        XCTAssertNotEqual(first, MealPlanner.inputsKey(targets: targets, goal: .maintain, household: household))
    }
}

final class ShoppingListTests: XCTestCase {
    private func plan(_ meals: [PlannedMeal]) -> MealPlan {
        MealPlan(weekStart: Fixture.date(2026, 12, 20, hour: 0), meals: meals, seed: 1, inputsKey: "")
    }

    func testPacksAndCosts() {
        let meal = PlannedMeal(id: "d0-breakfast", day: 0, slot: .breakfast, recipeId: "eggs_toast_banana",
                               userServings: 1, householdServings: 3)
        let list = ShoppingListBuilder.build(plan: plan([meal]), db: Fixture.db, prices: [:])
        let eggs = list.items.first { $0.id == "egg" }!
        XCTAssertEqual(eggs.amount, 12, accuracy: 0.001)
        XCTAssertEqual(eggs.packs, 1)
        let bananas = list.items.first { $0.id == "banana" }!
        XCTAssertEqual(bananas.packs, 4)
        XCTAssertTrue(list.items.first { $0.id == "salt" }!.isStaple)

        let checkout = list.checkoutCost(have: [], neededStaples: [])
        XCTAssertEqual(checkout, 2.30 + 2.79 + 4.99 + 4 * 0.27, accuracy: 0.001)
        let withButter = list.checkoutCost(have: ["butter"], neededStaples: [])
        XCTAssertEqual(checkout - withButter, 4.99, accuracy: 0.001)
        XCTAssertGreaterThan(list.checkoutCost(have: [], neededStaples: ["salt"]), checkout)
    }

    func testMeatSoldByWeightRoundsToQuarterPounds() {
        let meal = PlannedMeal(id: "d0-dinner", day: 0, slot: .dinner, recipeId: "teriyaki_chicken_bowls",
                               userServings: 1, householdServings: 2)
        let list = ShoppingListBuilder.build(plan: plan([meal]), db: Fixture.db, prices: [:])
        let chicken = list.items.first { $0.id == "chicken_breast" }!
        XCTAssertEqual(chicken.amount, 450, accuracy: 0.001)
        XCTAssertEqual(chicken.buyAmount, 453.6, accuracy: 0.01)
        XCTAssertEqual(chicken.checkoutCost, 4.02, accuracy: 0.001)
        XCTAssertEqual(ShoppingListBuilder.purchaseText(chicken, system: .imperial), "≈ 1 lb")
    }

    func testListMatchesPlanTotals() {
        var household = Household()
        household.adults = 2
        let input = MealPlanInputs(targets: NutritionEngine.targets(for: Fixture.profile()), goal: .maintain,
                                   household: household, prices: [:], weekStart: Fixture.date(2026, 12, 20, hour: 0), seed: 3)
        let mealPlan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        let list = ShoppingListBuilder.build(plan: mealPlan, db: Fixture.db, prices: [:])
        XCTAssertEqual(list.usedCost, MealPlanner.weeklyCost(mealPlan.meals, db: Fixture.db, prices: [:]), accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(list.checkoutCost(have: [], neededStaples: []), list.usedCost - list.items.filter { $0.isStaple }.reduce(0) { $0 + $1.usedCost } - 0.01)
        XCTAssertFalse(list.plainText(system: .imperial, have: [], neededStaples: []).isEmpty)
    }
}
