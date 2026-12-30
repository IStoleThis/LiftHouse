import XCTest
@testable import LiftHouseCore

/// An update must never cost anyone their progress.
final class SavedDataTests: XCTestCase {
    /// Written by version 1.0 before recipes, switched days and rearranged workouts existed.
    private func version1() throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "state-1.0", withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    func testVersion1SavesLoadInFull() throws {
        let data = try version1()
        let state = try JSONDecoder().decode(AppState.self, from: data)
        XCTAssertTrue(state.onboarded)
        XCTAssertEqual(state.profile.name, "Alex")
        XCTAssertEqual(state.program.totalCompleted, 2)
        XCTAssertEqual(state.program.sessionInWeek, 2)
        XCTAssertEqual(state.program.trainingMaxKg.count, 5)
        XCTAssertEqual(state.program.amraps.count, 3)
        XCTAssertNil(state.program.order)
        XCTAssertEqual(state.logs.count, 1)
        XCTAssertEqual(state.mealPlan?.meals.count, 28)
        XCTAssertEqual(state.priceOverrides, ["egg": 3.15])
        XCTAssertTrue(state.customRecipes.isEmpty && state.customIngredients.isEmpty && state.dayOverrides.isEmpty)

        XCTAssertEqual(state.schedule, TrainingSchedule())
        XCTAssertEqual([state.shoppingChecked, state.shoppingHave, state.stapleNeeds], [["rice"], ["oats"], ["salt"]])

        // Everything else version 1.0 wrote is still there, unchanged, after this version saves it.
        // (Those four hold sets, which are written in any order.)
        let old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let new = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        for (key, value) in old where !["schedule", "shoppingChecked", "shoppingHave", "stapleNeeds"].contains(key) {
            XCTAssertEqual(value as? NSObject, new[key] as? NSObject, key)
        }
    }

    func testNewSectionsRoundTrip() throws {
        var state = try JSONDecoder().decode(AppState.self, from: version1())
        var ingredient = CustomIngredient()
        ingredient.name = "Shrimp"
        ingredient.price = 9.5
        var recipe = CustomRecipe()
        recipe.name = "Shrimp tacos"
        recipe.slots = [.lunch, .dinner]
        recipe.items = [CustomRecipeItem(ingredientId: ingredient.id, amount: 1.5, unit: .lb)]
        recipe.steps = ["Season.", "Sear."]
        recipe.autoPlan = false
        state.customIngredients = [ingredient]
        state.customRecipes = [recipe]
        state.dayOverrides = ["2026-12-30": false]
        SessionQueue.swap(0, 1, in: &state.program, sessionsPerWeek: 3)
        state.mealPlan?.meals[0].picked = true
        let decoded = try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded, state)
    }

    func testOneBadRecipeDoesntTakeTheOthersWithIt() throws {
        let json = #"""
        {"onboarded": true,
         "customRecipes": [
            {"id": "my-1", "name": "Good"},
            {"id": "my-2"},
            "nonsense",
            {"id": "my-3", "name": "Partly odd", "slots": ["dinner", "brunch"], "servings": "four",
             "items": [{"id": "5B0B7F0A-6B1C-4C55-9E0B-0C6D9E4B8C11", "ingredientId": "egg", "amount": 2, "unit": "count"},
                       {"ingredientId": "egg", "amount": 2, "unit": "handful"}]}
         ],
         "customIngredients": [{"id": "my-4", "name": "Tofu", "unit": "furlong"}, 7]}
        """#
        let state = try JSONDecoder().decode(AppState.self, from: Data(json.utf8))
        XCTAssertEqual(state.customRecipes.map { $0.name }, ["Good", "Partly odd"])
        XCTAssertEqual(state.customRecipes[1].slots, [.dinner])
        XCTAssertEqual(state.customRecipes[1].servings, 4)
        XCTAssertEqual(state.customRecipes[1].items.count, 1)
        XCTAssertEqual(state.customIngredients.map { $0.name }, ["Tofu"])
        XCTAssertEqual(state.customIngredients[0].unit, .g)
    }
}
