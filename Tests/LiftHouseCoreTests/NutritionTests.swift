import XCTest
@testable import LiftHouseCore

final class NutritionTests: XCTestCase {
    func testMaintenanceTargets() {
        let targets = NutritionEngine.targets(for: Fixture.profile(goal: .maintain))
        // BMR = 10*81.6 + 6.25*177.8 - 5*30 + 5 = 1782.25
        XCTAssertEqual(targets.bmr, 1782.25, accuracy: 0.01)
        XCTAssertEqual(targets.tdee, 1782.25 * 1.375, accuracy: 0.01)
        XCTAssertEqual(targets.calories, 2450)
        XCTAssertEqual(targets.protein, 147)
        let fromMacros = targets.protein * 4 + targets.carbs * 4 + targets.fat * 9
        XCTAssertEqual(fromMacros, targets.calories, accuracy: 10)
        XCTAssertEqual(targets.weeklyChangeKg, 0, accuracy: 0.01)
    }

    func testCutAndBulkAdjustments() {
        let cut = NutritionEngine.targets(for: Fixture.profile(goal: .cut))
        XCTAssertEqual(cut.calories, 1960)
        XCTAssertEqual(cut.protein, 180)
        XCTAssertLessThan(cut.weeklyChangeKg, 0)

        let bulk = NutritionEngine.targets(for: Fixture.profile(goal: .bulk))
        XCTAssertEqual(bulk.calories, 2700)
        XCTAssertGreaterThan(bulk.weeklyChangeKg, 0)
    }

    func testCutNeverDropsBelowFloor() {
        var profile = BodyProfile()
        profile.sex = .female
        profile.age = 25
        profile.heightCm = 160
        profile.weightKg = 55
        profile.activity = .sedentary
        profile.goal = .cut
        let targets = NutritionEngine.targets(for: profile)
        XCTAssertGreaterThanOrEqual(targets.calories, 1200)
        XCTAssertGreaterThanOrEqual(targets.calories, (targets.bmr / 10).rounded() * 10 - 10)
    }

    func testHeavyUserProteinUsesReferenceWeight() {
        var profile = Fixture.profile(goal: .cut)
        profile.weightKg = 160
        let targets = NutritionEngine.targets(for: profile)
        // Capped at BMI-27 weight for 177.8 cm (~85.4 kg), not 160 kg.
        XCTAssertLessThan(targets.protein, 200)
    }

    func testSlotTargetsAddUp() {
        let targets = NutritionEngine.targets(for: Fixture.profile())
        for includeSnack in [true, false] {
            let slots = NutritionEngine.slotTargets(targets, includeSnack: includeSnack)
            let total = slots.values.reduce(0) { $0 + $1.calories }
            XCTAssertEqual(total, targets.calories, accuracy: 30)
            XCTAssertEqual(slots[.snack] != nil, includeSnack)
        }
    }
}
