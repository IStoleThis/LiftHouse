import XCTest

final class FlowTests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    private func launch(_ tab: Int) {
        app.launchArguments = ["-reset", "-demo", "-tab", "\(tab)"]
        app.launch()
    }

    private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)
        try? FileManager.default.createDirectory(atPath: "/tmp/ui", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ui/\(name).png"))
    }

    private func button(_ format: String, _ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label \(format) %@", text)).firstMatch
    }

    @discardableResult private func need(_ element: XCUIElement, _ what: String, _ timeout: TimeInterval = 15, line: UInt = #line) -> XCUIElement {
        if !element.waitForExistence(timeout: timeout) {
            snap("FAILED-\(what.replacingOccurrences(of: " ", with: "-"))")
            XCTFail("missing: \(what)\n\(app.debugDescription.prefix(6000))", line: line)
        }
        return element
    }

    /// Scrolls a sheet's list until a row shows up.
    @discardableResult private func find(_ element: XCUIElement, _ what: String) -> XCUIElement {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        return need(element, what)
    }

    private func scrollTo(_ element: XCUIElement, _ what: String) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        need(element, what)
        // Clear the floating tab bar.
        if element.frame.maxY > app.frame.height - 110 { app.swipeUp() }
    }

    func test1Program() {
        launch(1)
        let first = need(button("CONTAINS", "Full Body A"), "first workout", 60)
        let day = String(first.label.prefix(3))
        first.tap()
        need(button("BEGINSWITH", "Full Body B"), "other workout").tap()
        XCTAssertTrue(need(button("BEGINSWITH", day), "same day again").waitForExistence(timeout: 5))
        snap("ui-program-switched")
        XCTAssertTrue(button("BEGINSWITH", day).label.contains("Full Body B"), button("BEGINSWITH", day).label)
        // Now move it to the first rest day.
        button("BEGINSWITH", day).tap()
        let move = find(button("BEGINSWITH", "Move it to"), "move option")
        snap("ui-program-sheet")
        move.tap()
        need(button("BEGINSWITH", day), "day after move")
        snap("ui-program-moved")
        XCTAssertTrue(button("BEGINSWITH", day).label.contains("Recovery"), button("BEGINSWITH", day).label)
        // Turn that rest day back into a workout day.
        button("BEGINSWITH", day).tap()
        find(button("BEGINSWITH", "Add a workout"), "add option").tap()
        need(button("BEGINSWITH", day), "day after add")
        XCTAssertTrue(button("BEGINSWITH", day).label.contains("Full Body"), button("BEGINSWITH", day).label)
        // Survives a relaunch.
        let label = button("BEGINSWITH", day).label
        Thread.sleep(forTimeInterval: 1.5)
        app.terminate()
        app.launchArguments = ["-demo", "-tab", "1"]
        app.launch()
        XCTAssertEqual(need(button("BEGINSWITH", day), "day after relaunch", 60).label, label)
    }

    func test2Today() {
        launch(0)
        need(app.staticTexts["This week"], "today screen", 90)
        snap("ui-today-1")
        let change = button("BEGINSWITH", "Switch workout or rest")
        let restChange = button("BEGINSWITH", "Switch to a workout")
        for _ in 0..<5 where !change.exists && !restChange.exists { app.swipeUp() }
        if change.exists {
            scrollTo(change, "switch button")
            snap("ui-today-2")
            change.tap()
            let rest = need(button("BEGINSWITH", "Just rest"), "just rest")
            XCTAssertTrue(rest.isHittable, "resting should be visible without scrolling")
            snap("ui-today-sheet")
            rest.tap()
            need(restChange, "rest card")
            snap("ui-today-resting")
        }
        scrollTo(restChange, "rest switch")
        restChange.tap()
        snap("ui-today-rest-sheet")
        need(button("BEGINSWITH", "Move Full Body"), "move here").tap()
        need(change, "workout is back")
        app.swipeUp()
        app.swipeUp()
        snap("ui-today-meals")
        let dinner = need(app.buttons["Switch dinner"], "dinner switch on Today")
        if !dinner.isHittable { app.swipeUp() }
        dinner.tap()
        need(app.searchFields.firstMatch, "switch sheet from Today")
        app.buttons["Cancel"].firstMatch.tap()
    }

    func test3Meals() {
        launch(2)
        let breakfast = need(app.buttons["Switch breakfast"], "breakfast switch", 60)
        snap("ui-meals-1")
        breakfast.tap()
        let option = need(button("CONTAINS", "for this meal"), "an option")
        snap("ui-meal-options")
        for _ in 0..<4 where !option.isHittable { app.swipeUp() }
        let name = String(option.label.components(separatedBy: ", You:")[0])
        option.tap()
        need(button("CONTAINS", name), "new breakfast \(name)")
        // Every lunch through Saturday, from search, using something meant for another meal.
        scrollTo(app.buttons["Switch lunch"], "lunch switch")
        app.buttons["Switch lunch"].tap()
        need(app.switches.firstMatch, "rest of week toggle")
        app.switches.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let search = need(app.searchFields.firstMatch, "search")
        search.tap()
        search.typeText("yogurt")
        snap("ui-meal-search")
        let found = need(button("CONTAINS", "for this meal"), "search result")
        let lunch = String(found.label.components(separatedBy: ", You:")[0])
        found.tap()
        need(button("CONTAINS", lunch), "new lunch \(lunch)")
        // Trade dinners.
        scrollTo(app.buttons["Switch dinner"], "dinner switch")
        snap("ui-meals-2")
        app.buttons["Switch dinner"].tap()
        need(app.staticTexts["Trade with another day"], "trade section")
        snap("ui-meal-trade")
        app.buttons["Cancel"].firstMatch.tap()
    }

    func test4NewRecipe() {
        launch(2)
        need(app.buttons["Switch breakfast"], "meals", 60)
        scrollTo(app.buttons["Add a recipe"], "add recipe button")
        snap("ui-meals-bottom")
        app.buttons["Add a recipe"].tap()
        let name = need(app.textFields["Recipe name"], "name field")
        XCTAssertFalse(app.buttons["Save"].firstMatch.isEnabled)
        name.tap()
        name.typeText("Test tacos")
        snap("ui-editor-naming")
        app.buttons["Add ingredients"].tap()
        need(app.navigationBars["Add ingredients"], "ingredient list opens with the keyboard up")
        app.buttons["Done"].firstMatch.tap()
        need(app.textFields["Recipe name"], "editor again")
        app.buttons["Dinner"].firstMatch.tap()
        snap("ui-editor-blank")
        app.buttons["Add ingredients"].tap()
        let search = need(app.searchFields.firstMatch, "ingredient search")
        search.tap()
        search.typeText("turkey")
        need(button("BEGINSWITH", "Ground turkey"), "ground turkey").tap()
        need(app.buttons["Add to recipe"], "amount page")
        Thread.sleep(forTimeInterval: 1.5)
        snap("ui-amount")
        if app.keyboards.count == 0 { app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch.tap() }
        app.typeText("1")
        app.buttons["½"].tap()
        snap("ui-amount-filled")
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == '1.5'")).firstMatch.exists)
        if !app.buttons["Add to recipe"].isHittable { app.buttons["Done"].firstMatch.tap() }
        app.buttons["Add to recipe"].tap()
        // One that isn't listed.
        let again = need(app.searchFields.firstMatch, "back at the list")
        again.tap()
        again.typeText("Zucchini")
        need(button("BEGINSWITH", "Add \u{201C}Zucchini"), "new ingredient").tap()
        need(app.buttons["Count"], "ingredient page").tap()
        snap("ui-new-ingredient")
        app.buttons["Save"].firstMatch.tap()
        need(app.buttons["Add to recipe"], "amount for the new one")
        Thread.sleep(forTimeInterval: 1.5)
        if app.keyboards.count == 0 { app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).firstMatch.tap() }
        app.typeText("2")
        if !app.buttons["Add to recipe"].isHittable { app.buttons["Done"].firstMatch.tap() }
        app.buttons["Add to recipe"].tap()
        need(app.searchFields.firstMatch, "list again")
        need(app.buttons["Done"], "Done in reach after adding")
        snap("ui-ingredients-added")
        app.buttons["Done"].firstMatch.tap()
        need(button("BEGINSWITH", "Zucchini"), "zucchini in the recipe")
        snap("ui-editor-filled")
        button("BEGINSWITH", "Zucchini").tap()
        need(app.buttons["Remove from recipe"], "remove button")
        snap("ui-amount-existing")
        app.buttons["Remove from recipe"].tap()
        need(app.buttons["Add ingredients"], "editor after removing")
        XCTAssertFalse(button("BEGINSWITH", "Zucchini").waitForExistence(timeout: 2))
        XCTAssertTrue(button("BEGINSWITH", "Ground turkey").exists)
        app.swipeUp()
        let steps = app.textFields.matching(NSPredicate(format: "placeholderValue == 'One step per line'")).firstMatch
        let stepsView = app.textViews.firstMatch
        let field = steps.exists ? steps : stepsView
        field.tap()
        field.typeText("1. Brown the turkey\n2. Fill the tortillas")
        snap("ui-editor-steps")
        app.buttons["Done"].firstMatch.tap()
        app.swipeUp()
        snap("ui-editor-bottom")
        XCTAssertTrue(app.buttons["Save"].firstMatch.isEnabled)
        app.buttons["Save"].firstMatch.tap()
        let all = need(app.buttons["All recipes"], "meals after saving")
        if !all.isHittable { app.swipeUp() }
        all.tap()
        need(button("CONTAINS", "Test tacos"), "recipe in the list").tap()
        need(app.staticTexts["Brown the turkey"], "steps without numbers")
        snap("ui-recipe-page")
        app.swipeUp()
        app.swipeUp()
        snap("ui-recipe-page-2")
    }

    func test5NewRecipeFromTheSwitchSheet() {
        launch(2)
        need(app.buttons["Switch breakfast"], "meals", 60)
        app.buttons["Switch breakfast"].tap()
        let add = need(app.buttons["Add your own recipe"], "add your own")
        for _ in 0..<4 where !add.isHittable { app.swipeUp() }
        add.tap()
        let name = need(app.textFields["Recipe name"], "name field")
        name.tap()
        name.typeText("Quick shake")
        app.swipeUp()
        app.swipeUp()
        scrollTo(app.buttons["I'll enter it"], "enter nutrition")
        app.buttons["I'll enter it"].tap()
        let calories = app.textFields.matching(NSPredicate(format: "placeholderValue == '0'")).element(boundBy: 0)
        need(calories, "calories").tap()
        calories.typeText("350")
        snap("ui-nested-editor")
        app.buttons["Save"].firstMatch.tap()
        // Both sheets close and the meal is the new recipe.
        need(button("CONTAINS", "Quick shake"), "breakfast is the new recipe")
        XCTAssertFalse(app.textFields["Recipe name"].exists)
        XCTAssertTrue(app.buttons["Switch breakfast"].waitForExistence(timeout: 5) && app.buttons["Switch breakfast"].isHittable)
        snap("ui-nested-done")
    }

    func test6EditAndDelete() {
        launch(2)
        need(app.buttons["Switch breakfast"], "meals", 60)
        let chili = button("CONTAINS", "Mom's turkey chili")
        scrollTo(chili, "chili card")
        chili.tap()
        need(app.buttons["More"], "recipe menu").tap()
        snap("ui-recipe-menu")
        need(app.buttons["Delete recipe"], "delete").tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete recipe'"))
        Thread.sleep(forTimeInterval: 1)
        snap("ui-delete-confirm")
        confirm.element(boundBy: confirm.count - 1).tap()
        need(app.buttons["Switch dinner"], "back on Meals")
        XCTAssertFalse(chili.waitForExistence(timeout: 2))
        snap("ui-deleted")
        // Your own version of a bundled recipe replaces it in the plan.
        let breakfast = app.buttons["Switch breakfast"]
        for _ in 0..<4 where !(breakfast.exists && breakfast.isHittable) { app.swipeDown() }
        button("CONTAINS", "BREAKFAST").tap()
        need(app.buttons["More"], "recipe menu again").tap()
        need(app.buttons["Make my own version"], "own version").tap()
        need(app.textFields["Recipe name"], "editor for the copy")
        snap("ui-own-version")
        app.buttons["Save"].firstMatch.tap()
        need(app.staticTexts["your recipe"], "page now shows your version")
        snap("ui-own-version-saved")
    }
}
