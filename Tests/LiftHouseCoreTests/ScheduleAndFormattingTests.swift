import XCTest
@testable import LiftHouseCore

final class ScheduleTests: XCTestCase {
    private let calendar = Fixture.utcCalendar()

    private func log(on date: Date) -> SessionLog {
        let session = Fixture.nextSession(Fixture.program(), Fixture.context())
        return Fixture.complete(session, date: date)
    }

    func testUpcomingDaysMapWorkoutsInOrder() {
        let monday = Fixture.date(2026, 12, 21)
        let days = ScheduleEngine.upcomingDays(from: monday, count: 7, schedule: TrainingSchedule(), logs: [], calendar: calendar)
        XCTAssertEqual(days.map { $0.isWorkoutDay }, [true, false, true, false, true, false, false])
        XCTAssertEqual(days.compactMap { $0.sessionOffset }, [0, 1, 2])
    }

    func testTrainingTodayShiftsTheQueue() {
        let monday = Fixture.date(2026, 12, 21)
        let days = ScheduleEngine.upcomingDays(from: monday, count: 7, schedule: TrainingSchedule(),
                                               logs: [log(on: monday)], calendar: calendar)
        XCTAssertTrue(days[0].isCompleted)
        XCTAssertEqual(days[2].sessionOffset, 0)
    }

    func testPlanWeekStartsOnShoppingDay() {
        let monday = Fixture.date(2026, 12, 21)
        let start = ScheduleEngine.planWeekStart(for: monday, startWeekday: 1, calendar: calendar)
        XCTAssertTrue(calendar.isDate(start, inSameDayAs: Fixture.date(2026, 12, 20)))
        XCTAssertEqual(ScheduleEngine.dayIndex(of: monday, inWeekStarting: start, calendar: calendar), 1)
        XCTAssertNil(ScheduleEngine.dayIndex(of: Fixture.date(2026, 12, 28), inWeekStarting: start, calendar: calendar))
    }

    func testWeekStreakCountsCompletedWeeks() {
        let dates = [7, 9, 11, 14, 16, 18].map { Fixture.date(2026, 12, $0) }
        let logs = dates.map { log(on: $0) }
        let streak = ScheduleEngine.weekStreak(logs: logs, schedule: TrainingSchedule(), now: Fixture.date(2026, 12, 21),
                                               calendar: calendar)
        XCTAssertEqual(streak, 2)
        let progress = ScheduleEngine.weekProgress(logs: logs, schedule: TrainingSchedule(), now: Fixture.date(2026, 12, 21),
                                                   calendar: calendar)
        XCTAssertEqual(progress.done, 0)
        XCTAssertEqual(progress.planned, 3)
    }
}

final class FormattingTests: XCTestCase {
    func testFractions() {
        XCTAssertEqual(QuantityFormatter.fraction(1.5), "1½")
        XCTAssertEqual(QuantityFormatter.fraction(0.25), "¼")
        XCTAssertEqual(QuantityFormatter.fraction(2), "2")
        XCTAssertEqual(QuantityFormatter.fraction(0.33), "⅓")
        XCTAssertEqual(QuantityFormatter.fraction(0.99), "1")
    }

    func testIngredientDescriptions() {
        let db = Fixture.db
        XCTAssertEqual(QuantityFormatter.describe(3, of: db.ingredient("egg")!, system: .imperial), "3 eggs")
        XCTAssertEqual(QuantityFormatter.describe(1, of: db.ingredient("egg")!, system: .imperial), "1 egg")
        XCTAssertEqual(QuantityFormatter.describe(0.5, of: db.ingredient("onion")!, system: .imperial), "½ onion")
        XCTAssertEqual(QuantityFormatter.describe(45, of: db.ingredient("whey")!, system: .imperial), "1½ scoops")
        XCTAssertEqual(QuantityFormatter.describe(185, of: db.ingredient("rice")!, system: .imperial), "1 cup")
        XCTAssertEqual(QuantityFormatter.describe(185, of: db.ingredient("rice")!, system: .metric), "185 g")
        XCTAssertEqual(QuantityFormatter.shoppingAmount(6.5, of: db.ingredient("banana")!, system: .imperial), "7 bananas")
    }

    func testPlateMath() {
        let bar = Fixture.lb(45)
        XCTAssertEqual(Units.platesPerSide(totalKg: Fixture.lb(225), barKg: bar, system: .imperial), [45, 45])
        XCTAssertEqual(Units.platesPerSide(totalKg: Fixture.lb(185), barKg: bar, system: .imperial), [45, 25])
        XCTAssertEqual(Units.plateDescription(totalKg: bar, barKg: bar, system: .imperial), "Empty bar")
        XCTAssertEqual(Units.displayWeight(Units.roundBarbell(Fixture.lb(117), barKg: bar, system: .imperial), .imperial), 115, accuracy: 0.001)
        XCTAssertEqual(Units.displayWeight(Units.roundBarbell(Fixture.lb(20), barKg: bar, system: .imperial), .imperial), 45, accuracy: 0.001)
    }

    func testNumberFormatting() {
        XCTAssertEqual(Units.formatNumber(2.50, maxFractionDigits: 2), "2.5")
        XCTAssertEqual(Units.formatNumber(180.0, maxFractionDigits: 1), "180")
        XCTAssertEqual(Units.grouped(2450), "2,450")
        XCTAssertEqual(Units.formatHeight(177.8, .imperial), "5′ 10″")
        XCTAssertEqual(StrengthProfile.estimateOneRepMax(weight: 100, reps: 1), 100)
        XCTAssertEqual(StrengthProfile.estimateOneRepMax(weight: 100, reps: 10), 133.33, accuracy: 0.01)
    }
}

final class AppStateTests: XCTestCase {
    func testRoundTrip() throws {
        var state = AppState()
        state.onboarded = true
        state.strength = Fixture.strength()
        state.program = Fixture.program()
        state.household.kids = 2
        state.shoppingHave = ["rice"]
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(AppState.self, from: data)
        XCTAssertEqual(decoded, state)
    }

    func testLenientDecodingKeepsGoodSections() throws {
        let json = #"{"onboarded": true, "household": {"broken": 1}, "units": "metric"}"#
        let decoded = try JSONDecoder().decode(AppState.self, from: Data(json.utf8))
        XCTAssertTrue(decoded.onboarded)
        XCTAssertEqual(decoded.units, .metric)
        XCTAssertEqual(decoded.household, Household())
    }
}
