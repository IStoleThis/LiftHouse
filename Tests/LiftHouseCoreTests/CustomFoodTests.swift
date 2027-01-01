import XCTest
@testable import LiftHouseCore

final class AmountUnitTests: XCTestCase {
    private func base(_ amount: Double, _ unit: AmountUnit, _ id: String) -> Double? {
        unit.baseQuantity(amount, of: Fixture.db.ingredient(id)!)
    }

    func testTypedAmountsBecomeBaseUnits() {
        XCTAssertEqual(base(1.5, .lb, "chicken_breast")!, 680.4, accuracy: 0.1)
        XCTAssertEqual(base(12, .oz, "chicken_breast")!, 340.2, accuracy: 0.1)
        XCTAssertEqual(base(2, .cup, "rice")!, 370, accuracy: 0.001)
        XCTAssertEqual(base(1, .tbsp, "olive_oil")!, 14.787, accuracy: 0.001)
        XCTAssertEqual(base(2, .scoop, "whey")!, 60, accuracy: 0.001)
        XCTAssertEqual(base(3, .count, "egg")!, 3, accuracy: 0.001)
        XCTAssertEqual(base(1, .tbsp, "salt")!, 3, accuracy: 0.001)
    }

    func testUnitsThatDontFitAreRejected() {
        XCTAssertNil(base(1, .cup, "chicken_breast"), "chicken has no cup weight")
        XCTAssertNil(base(1, .lb, "egg"))
        XCTAssertNil(base(1, .scoop, "rice"))
    }

    func testEveryOfferedUnitConverts() {
        for ingredient in Fixture.db.ingredients {
            for system in UnitSystem.allCases {
                let options = AmountUnit.options(for: ingredient, system: system)
                XCTAssertFalse(options.isEmpty, ingredient.id)
                for unit in options {
                    XCTAssertGreaterThan(unit.baseQuantity(1, of: ingredient) ?? 0, 0, "\(ingredient.id) \(unit)")
                }
            }
        }
    }

    func testAmountText() {
        XCTAssertEqual(AmountUnit.cup.text(1.5), "1½ cups")
        XCTAssertEqual(AmountUnit.cup.text(0.25), "¼ cup")
        XCTAssertEqual(AmountUnit.lb.text(1.25), "1.25 lb")
        XCTAssertEqual(AmountUnit.count.text(3), "3")
        XCTAssertEqual(AmountUnit.scoop.text(2, of: Fixture.db.ingredient("whey")!), "2 scoops")
    }
}

final class CustomRecipeTests: XCTestCase {
    private func avocado() -> CustomIngredient {
        var item = CustomIngredient()
        item.name = " Avocado "
        item.aisle = .produce
        item.measure(by: .piece, system: .imperial)
        item.price = 1.25
        item.kcal = 240
        item.protein = 3
        item.carbs = 13
        item.fat = 22
        return item
    }

    private func toast(_ avocadoId: String) -> CustomRecipe {
        var recipe = CustomRecipe()
        recipe.name = "Avocado toast"
        recipe.slots = [.breakfast]
        recipe.servings = 2
        recipe.minutes = 10
        recipe.items = [
            CustomRecipeItem(ingredientId: avocadoId, amount: 1, unit: .count),
            CustomRecipeItem(ingredientId: "bread", amount: 4, unit: .count)
        ]
        recipe.steps = ["Toast the bread.", "Mash and spread the avocado."]
        return recipe
    }

    func testRecipeWithYourOwnIngredient() {
        let avocado = avocado()
        let db = Fixture.db.adding(ingredients: [avocado], recipes: [toast(avocado.id)])
        let recipe = db.recipes(for: .breakfast).first { $0.isCustom }!
        XCTAssertEqual(recipe.name, "Avocado toast")
        // Half an avocado and two slices each.
        let nutrition = db.nutrition(of: recipe)
        XCTAssertEqual(nutrition.kcal, 240 / 2 + 80 * 2, accuracy: 0.001)
        XCTAssertEqual(nutrition.protein, 1.5 + 8, accuracy: 0.001)
        XCTAssertEqual(db.costPerServing(of: recipe, overrides: [:]), 1.25 / 2 + 2.79 / 20 * 2, accuracy: 0.001)
        XCTAssertTrue(db.isCostKnown(recipe, overrides: [:]))
        XCTAssertEqual(QuantityFormatter.describe(2, of: db.ingredient(avocado.id)!, system: .imperial), "2")
        XCTAssertEqual(db.ingredient(avocado.id)?.name, "Avocado")
        // The bundled catalog is untouched.
        XCTAssertNil(Fixture.db.ingredient(avocado.id))
        XCTAssertEqual(db.recipes.count, Fixture.db.recipes.count + 1)
    }

    func testIngredientsLandOnTheGroceryList() {
        var avocado = avocado()
        var db = Fixture.db.adding(ingredients: [avocado], recipes: [toast(avocado.id)])
        let recipeId = db.recipes.last!.id
        let meal = PlannedMeal(id: "d0-breakfast", day: 0, slot: .breakfast, recipeId: recipeId, userServings: 1, householdServings: 2)
        let plan = MealPlan(weekStart: Fixture.date(2026, 12, 27, hour: 0), meals: [meal], seed: 1, inputsKey: "")
        var item = ShoppingListBuilder.build(plan: plan, db: db, prices: [:]).items.first { $0.id == avocado.id }!
        XCTAssertEqual(item.ingredient.aisle, .produce)
        XCTAssertEqual(ShoppingListBuilder.purchaseText(item, system: .imperial), "2")
        XCTAssertEqual(item.checkoutCost, 2.50, accuracy: 0.001)

        // Without a price it's still listed, but doesn't pretend to be free or guess a package.
        avocado.measure(by: .g, system: .imperial)
        avocado.price = 0
        var recipe = toast(avocado.id)
        recipe.items[0] = CustomRecipeItem(ingredientId: avocado.id, amount: 8, unit: .oz)
        db = Fixture.db.adding(ingredients: [avocado], recipes: [recipe])
        var updated = plan
        updated.meals[0].recipeId = recipe.id
        item = ShoppingListBuilder.build(plan: updated, db: db, prices: [:]).items.first { $0.id == avocado.id }!
        XCTAssertFalse(item.isPriced)
        XCTAssertEqual(item.checkoutCost, 0)
        XCTAssertEqual(ShoppingListBuilder.purchaseText(item, system: .imperial), "12 oz")
        XCTAssertFalse(db.isCostKnown(db.recipe(recipe.id)!, overrides: [:]))
        XCTAssertEqual(db.unpriced(in: db.recipe(recipe.id)!, overrides: [:]).map { $0.id }, [avocado.id])
        // Setting a price on the Grocery prices screen fixes that.
        XCTAssertTrue(db.isCostKnown(db.recipe(recipe.id)!, overrides: [avocado.id: 4]))
    }

    func testEnteredNutritionWins() {
        var recipe = toast("nobody")
        recipe.entersNutrition = true
        recipe.kcal = 410
        recipe.protein = 14
        let db = Fixture.db.adding(ingredients: [], recipes: [recipe])
        XCTAssertEqual(db.nutrition(ofRecipeId: recipe.id).kcal, 410)
        XCTAssertEqual(db.nutrition(ofDraft: recipe).protein, 14)
        // The ingredient that no longer exists is skipped, not fatal.
        XCTAssertEqual(db.recipe(recipe.id)?.items.map { $0.id }, ["bread"])
    }

    func testSameIngredientTwiceIsAddedUp() {
        var recipe = toast("bread")
        recipe.items.append(CustomRecipeItem(ingredientId: "butter", amount: 1, unit: .tbsp))
        recipe.items.append(CustomRecipeItem(ingredientId: "butter", amount: 1, unit: .tbsp))
        let items = Fixture.db.adding(ingredients: [], recipes: [recipe]).recipe(recipe.id)!.items
        XCTAssertEqual(items.map { $0.id }, ["bread", "butter"])
        XCTAssertEqual(items[0].qty, 2.5, accuracy: 0.001)
        XCTAssertEqual(items[1].qty, 227.0 / 16, accuracy: 0.05)
    }

    func testMissingNutritionIsPointedOut() {
        var plain = avocado()
        plain.kcal = 0
        plain.protein = 0
        plain.carbs = 0
        plain.fat = 0
        let db = Fixture.db.adding(ingredients: [plain], recipes: [toast(plain.id)])
        XCTAssertEqual(db.withoutNutrition(in: db.recipes.last!).map { $0.name }, ["Avocado"])
        let bundled = Fixture.db.recipes.flatMap { Fixture.db.withoutNutrition(in: $0) }
        XCTAssertTrue(bundled.isEmpty, "salt and spices are fine without numbers")
    }

    func testWhatIsStillMissing() {
        var recipe = CustomRecipe()
        XCTAssertNotNil(recipe.problem)
        recipe.name = "Chili"
        XCTAssertNotNil(recipe.problem)
        recipe.slots = [.dinner]
        XCTAssertNotNil(recipe.problem)
        recipe.entersNutrition = true
        recipe.kcal = 500
        XCTAssertNil(recipe.problem, "calories alone are enough")
        recipe.entersNutrition = false
        XCTAssertNotNil(recipe.problem)
        recipe.items = [CustomRecipeItem(ingredientId: "black_beans", amount: 2, unit: .cup)]
        XCTAssertNil(recipe.problem)
    }

    func testStepsFromTypedOrPastedText() {
        let text = """
        1. Boil the pasta.
        2) Brown the beef

          - Add 2 cups of sauce
        • Simmer
        2 eggs go in last
        1.5 cups of cheese on top
        10. Serve
        """
        XCTAssertEqual(CustomRecipe.steps(from: text), [
            "Boil the pasta.", "Brown the beef", "Add 2 cups of sauce", "Simmer", "2 eggs go in last",
            "1.5 cups of cheese on top", "Serve"
        ])
        XCTAssertEqual(CustomRecipe.steps(from: " \n\n"), [])
    }

    func testYourVersionOfABundledRecipeStartsIdentical() {
        for system in UnitSystem.allCases {
            for recipe in Fixture.db.recipes {
                let copy = CustomRecipe(copying: recipe, from: Fixture.db, servings: 4, system: system)
                XCTAssertNil(copy.problem, recipe.id)
                XCTAssertEqual(copy.items.count, recipe.items.count, recipe.id)
                let db = Fixture.db.adding(ingredients: [], recipes: [copy])
                let mine = db.nutrition(ofRecipeId: copy.id)
                let original = Fixture.db.nutrition(of: recipe)
                XCTAssertEqual(mine.kcal, original.kcal, accuracy: 0.01, recipe.id)
                XCTAssertEqual(mine.protein, original.protein, accuracy: 0.01, recipe.id)
                XCTAssertEqual(db.costPerServing(of: db.recipe(copy.id)!, overrides: [:]),
                               Fixture.db.costPerServing(of: recipe, overrides: [:]), accuracy: 0.001, recipe.id)
            }
        }
    }

    func testSillyNumbersStayInRange() {
        var item = CustomIngredient()
        item.name = "Typo"
        item.kcal = 1e30
        item.price = -4
        item.packAmount = 0
        item.labelAmount = .nan
        var recipe = toast(item.id)
        recipe.items[0] = CustomRecipeItem(ingredientId: item.id, amount: 1e40, unit: .lb)
        recipe.servings = 0
        let db = Fixture.db.adding(ingredients: [item], recipes: [recipe])
        let nutrition = db.nutrition(ofRecipeId: recipe.id)
        // Views turn these into Int, which would crash the app on something huge or not a number.
        XCTAssertNotNil(Int(exactly: nutrition.kcal.rounded()))
        XCTAssertNotNil(Int(exactly: (nutrition.kcal * 100).rounded()))
        XCTAssertGreaterThanOrEqual(db.costPerServing(of: db.recipe(recipe.id)!, overrides: [:]), 0)
        recipe.entersNutrition = true
        recipe.kcal = .infinity
        XCTAssertEqual(recipe.enteredNutrition.kcal, 0)
    }
}


final class PantryItemForecastTests: XCTestCase {
    func testPantryRunoutForecastUsesWeeklyConsumption() {
        let item = PantryItem(name: "Rice", quantity: 2, unit: "lb", expiresOn: nil,
                              weeklyUsage: 1, packageSize: 5)
        XCTAssertEqual(item.estimatedDaysRemaining ?? -1, 14, accuracy: 0.001)
        XCTAssertFalse(item.needsRestock)
    }

    func testPantryItemIsRestockCandidateAtSevenDaysOrLess() {
        let item = PantryItem(name: "Milk", quantity: 0.5, unit: "gallon", expiresOn: nil,
                              weeklyUsage: 1)
        XCTAssertEqual(item.estimatedDaysRemaining ?? -1, 3.5, accuracy: 0.001)
        XCTAssertTrue(item.needsRestock)
    }

    func testOldPantryRecordsDecodeWithoutNewBarcodeFields() throws {
        let data = Data(#"{"id":"00000000-0000-0000-0000-000000000001","ingredientId":null,"name":"Oats","quantity":2,"unit":"cups","expiresOn":null,"location":"pantry"}"#.utf8)
        let item = try JSONDecoder().decode(PantryItem.self, from: data)
        XCTAssertEqual(item.name, "Oats")
        XCTAssertNil(item.barcode)
        XCTAssertNil(item.weeklyUsage)
        XCTAssertNil(item.packageSize)
    }
}


final class RecipeDietaryFilterTests: XCTestCase {
    private func recipe(_ name: String, ingredient: String) -> Recipe {
        Recipe(id: name.lowercased(), name: name, slots: [.dinner], goals: [], tags: [],
               minutes: 10, items: [RecipeItem(id: ingredient, qty: 1)], steps: [], tip: nil)
    }

    func testVegetarianAndVeganFiltersExcludeAnimalIngredients() {
        let chicken = recipe("Chicken bowl", ingredient: "chicken_breast")
        let egg = recipe("Egg toast", ingredient: "egg")
        let beans = recipe("Bean bowl", ingredient: "black_beans")

        XCTAssertFalse(RecipeDietaryFilter.allows(chicken, in: Fixture.db, preference: .vegetarian, excluding: []))
        XCTAssertFalse(RecipeDietaryFilter.allows(chicken, in: Fixture.db, preference: .vegan, excluding: []))
        XCTAssertTrue(RecipeDietaryFilter.allows(egg, in: Fixture.db, preference: .vegetarian, excluding: []))
        XCTAssertFalse(RecipeDietaryFilter.allows(egg, in: Fixture.db, preference: .vegan, excluding: []))
        XCTAssertTrue(RecipeDietaryFilter.allows(beans, in: Fixture.db, preference: .vegan, excluding: []))
    }

    func testExcludedIngredientHidesRecipeRegardlessOfDietPreference() {
        let recipe = recipe("Bean bowl", ingredient: "black_beans")
        XCTAssertFalse(RecipeDietaryFilter.allows(recipe, in: Fixture.db, preference: .anything,
                                                   excluding: ["black_beans"]))
    }
}
