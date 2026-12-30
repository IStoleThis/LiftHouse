import XCTest
@testable import LiftHouseCore

final class MealSwitchingTests: XCTestCase {
    private func inputs(goal: Goal = .maintain, budget: Double = 400, leftovers: Bool = false, seed: UInt64 = 42) -> MealPlanInputs {
        var household = Household()
        household.adults = 1
        household.kids = 2
        household.weeklyBudget = budget
        household.leftoversForLunch = leftovers
        return MealPlanInputs(targets: NutritionEngine.targets(for: Fixture.profile(goal: goal)), goal: goal,
                              household: household, prices: [:], weekStart: Fixture.date(2026, 12, 27, hour: 0), seed: seed)
    }

    private func chili(slots: [MealSlot] = [.dinner], kcal: Double = 620, protein: Double = 45) -> CustomRecipe {
        var recipe = CustomRecipe()
        recipe.name = "House chili"
        recipe.slots = slots
        recipe.items = [CustomRecipeItem(ingredientId: "ground_beef", amount: 1, unit: .lb)]
        recipe.entersNutrition = true
        recipe.kcal = kcal
        recipe.protein = protein
        return recipe
    }

    private func dinner(_ day: Int, _ plan: MealPlan) -> PlannedMeal { plan.meal(id: "d\(day)-dinner")! }
    private func lunch(_ day: Int, _ plan: MealPlan) -> PlannedMeal { plan.meal(id: "d\(day)-lunch")! }

    func testTradingTwoDinners() {
        let input = inputs()
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        let partner = MealPlanner.tradePartners(for: "d1-dinner", in: plan).last!
        let traded = MealPlanner.trade("d1-dinner", with: partner.id, in: plan, db: Fixture.db, inputs: input)
        XCTAssertEqual(dinner(1, traded).recipeId, partner.recipeId)
        XCTAssertEqual(traded.meal(id: partner.id)?.recipeId, dinner(1, plan).recipeId)
        XCTAssertEqual(MealPlanner.weeklyCost(traded.meals, db: Fixture.db, prices: [:]),
                       MealPlanner.weeklyCost(plan.meals, db: Fixture.db, prices: [:]), accuracy: 0.001)
        let untouched = plan.meals.filter { $0.id != "d1-dinner" && $0.id != partner.id }
        for meal in untouched { XCTAssertEqual(traded.meal(id: meal.id), meal) }
        // And back again.
        let back = MealPlanner.trade("d1-dinner", with: partner.id, in: traded, db: Fixture.db, inputs: input)
        XCTAssertEqual(back.meals.map { $0.recipeId }, plan.meals.map { $0.recipeId })
    }

    func testLeftoverLunchesFollowATrade() {
        let input = inputs(leftovers: true)
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        // Neighbouring days are the tricky case: one dinner's lunch sits next to the other dinner.
        let traded = MealPlanner.trade("d2-dinner", with: "d3-dinner", in: plan, db: Fixture.db, inputs: input)
        XCTAssertEqual(dinner(2, traded).recipeId, dinner(3, plan).recipeId)
        XCTAssertEqual(dinner(3, traded).recipeId, dinner(2, plan).recipeId)
        for day in 1..<7 {
            XCTAssertEqual(lunch(day, traded).recipeId, dinner(day - 1, traded).recipeId, "day \(day)")
            XCTAssertTrue(lunch(day, traded).isLeftovers)
        }
    }

    func testTradePartners() {
        let input = inputs(leftovers: true)
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        let partners = MealPlanner.tradePartners(for: "d4-dinner", from: 3, in: plan)
        XCTAssertFalse(partners.isEmpty)
        for partner in partners {
            XCTAssertEqual(partner.slot, .dinner)
            XCTAssertGreaterThanOrEqual(partner.day, 3)
            XCTAssertNotEqual(partner.recipeId, dinner(4, plan).recipeId)
        }
        XCTAssertTrue(MealPlanner.tradePartners(for: "d3-lunch", in: plan).isEmpty, "leftovers belong to their dinner")
    }

    func testOneBreakfastForTheRestOfTheWeek() {
        let input = inputs()
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        let updated = MealPlanner.replaceAll(.breakfast, from: 3, with: "eggs_toast_banana", in: plan, db: Fixture.db, inputs: input)
        for day in 0..<7 {
            let meal = updated.meal(id: "d\(day)-breakfast")!
            if day < 3 {
                XCTAssertEqual(meal, plan.meal(id: meal.id))
            } else {
                XCTAssertEqual(meal.recipeId, "eggs_toast_banana")
                XCTAssertTrue(meal.isPicked)
            }
        }
    }

    func testRebuildingKeepsWhatYouPicked() {
        for leftovers in [false, true] {
            let input = inputs(goal: .cut, budget: 120, leftovers: leftovers)
            var plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
            XCTAssertFalse(plan.meals.contains { $0.isPicked })
            // The priciest option, which a tight budget would swap out if it could.
            let pick = MealPlanner.options(for: "d2-dinner", in: plan, db: Fixture.db, inputs: input).max { $0.cost < $1.cost }!
            plan = MealPlanner.replace(mealId: "d2-dinner", with: pick.id, in: plan, db: Fixture.db, inputs: input)
            plan = MealPlanner.replace(mealId: "d5-breakfast", with: "eggs_toast_banana", in: plan, db: Fixture.db, inputs: input)
            for seed in [UInt64(1), 2, 3] {
                var next = input
                next.seed = seed
                let rebuilt = MealPlanner.makePlan(db: Fixture.db, inputs: next, keepingPicksFrom: plan)
                XCTAssertEqual(dinner(2, rebuilt).recipeId, pick.id)
                XCTAssertEqual(rebuilt.meal(id: "d5-breakfast")?.recipeId, "eggs_toast_banana")
                XCTAssertEqual(rebuilt.meals.filter { $0.isPicked }.count, 2)
                XCTAssertEqual(Set(rebuilt.meals.map { $0.id }).count, rebuilt.meals.count)
                if leftovers { XCTAssertEqual(lunch(3, rebuilt).recipeId, pick.id) }
                // Starting fresh really does start fresh.
                XCTAssertFalse(MealPlanner.makePlan(db: Fixture.db, inputs: next).meals.contains { $0.isPicked })
            }
        }
    }

    func testYourRecipesShowUpInNewPlans() {
        let recipe = chili()
        let db = Fixture.db.adding(ingredients: [], recipes: [recipe])
        let planned = (UInt64(1)...10).filter { seed in
            MealPlanner.makePlan(db: db, inputs: inputs(seed: seed)).meals.contains { $0.recipeId == recipe.id }
        }
        XCTAssertGreaterThanOrEqual(planned.count, 7)

        var manual = recipe
        manual.autoPlan = false
        let quiet = Fixture.db.adding(ingredients: [], recipes: [manual])
        for seed in UInt64(1)...10 {
            let plan = MealPlanner.makePlan(db: quiet, inputs: inputs(budget: 90, seed: seed))
            XCTAssertFalse(plan.meals.contains { $0.recipeId == recipe.id })
            // Still there when you go looking for it.
            XCTAssertTrue(MealPlanner.options(for: "d0-dinner", in: plan, db: quiet, inputs: inputs()).contains { $0.id == recipe.id })
        }
    }

    func testAMissingPriceIsNotABargain() {
        var saffron = CustomIngredient()
        saffron.name = "Saffron"
        var recipe = chili(kcal: 700, protein: 60)
        recipe.items = [CustomRecipeItem(ingredientId: saffron.id, amount: 1, unit: .lb)]
        let db = Fixture.db.adding(ingredients: [saffron], recipes: [recipe])
        let week = MealPlanner.makePlan(db: Fixture.db, inputs: inputs()).meals

        var tight = inputs(budget: 100)
        let fitted = MealPlanner.fitBudget(week, db: db, inputs: tight)
        XCTAssertNotEqual(fitted, week, "the budget forces some swaps")
        XCTAssertFalse(fitted.contains { $0.recipeId == recipe.id })
        // With a real price that low, it's exactly what a tight budget should reach for.
        tight.prices = [saffron.id: 0.10]
        XCTAssertTrue(MealPlanner.fitBudget(week, db: db, inputs: tight).contains { $0.recipeId == recipe.id })
    }

    func testBreakfastForDinner() {
        let input = inputs()
        let plan = MealPlanner.makePlan(db: Fixture.db, inputs: input)
        let fitting = MealPlanner.options(for: "d0-dinner", in: plan, db: Fixture.db, inputs: input)
        let everything = MealPlanner.options(for: "d0-dinner", in: plan, db: Fixture.db, inputs: input, anySlot: true)
        XCTAssertTrue(fitting.allSatisfy { $0.recipe.slots.contains(.dinner) })
        XCTAssertEqual(everything.count, Fixture.db.recipes.count - 1)
    }

    func testDeletingARecipeRefillsItsMeals() {
        let recipe = chili()
        let db = Fixture.db.adding(ingredients: [], recipes: [recipe])
        for leftovers in [false, true] {
            let input = inputs(leftovers: leftovers)
            var plan = MealPlanner.makePlan(db: db, inputs: input)
            plan = MealPlanner.replace(mealId: "d1-dinner", with: recipe.id, in: plan, db: db, inputs: input)
            plan = MealPlanner.replace(mealId: "d4-lunch", with: recipe.id, in: plan, db: db, inputs: input)
            let updated = MealPlanner.removeRecipe(recipe.id, from: plan, db: db, inputs: input)
            XCTAssertFalse(updated.meals.contains { $0.recipeId == recipe.id })
            XCTAssertEqual(updated.meals.map { $0.id }, plan.meals.map { $0.id })
            XCTAssertTrue(updated.meals.allSatisfy { Fixture.db.recipe($0.recipeId) != nil })
            XCTAssertFalse(updated.meal(id: "d1-dinner")!.isPicked)
            if leftovers { XCTAssertEqual(lunch(2, updated).recipeId, dinner(1, updated).recipeId) }
        }
    }

    func testEditingARecipeResizesYourPortion() {
        var recipe = chili(kcal: 400)
        let input = inputs()
        var db = Fixture.db.adding(ingredients: [], recipes: [recipe])
        var plan = MealPlanner.makePlan(db: db, inputs: input)
        plan = MealPlanner.replace(mealId: "d1-dinner", with: recipe.id, in: plan, db: db, inputs: input)
        let before = dinner(1, plan).userServings
        recipe.kcal = 800
        db = Fixture.db.adding(ingredients: [], recipes: [recipe])
        let updated = MealPlanner.resize(recipeId: recipe.id, in: plan, db: db, inputs: input)
        XCTAssertEqual(dinner(1, updated).userServings, before / 2, accuracy: 0.13)
        XCTAssertTrue(dinner(1, updated).isPicked)
    }
}
