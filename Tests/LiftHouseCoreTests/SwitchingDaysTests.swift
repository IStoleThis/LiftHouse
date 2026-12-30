import XCTest
@testable import LiftHouseCore

final class SessionQueueTests: XCTestCase {
    private func at(_ cycle: Int, _ week: Int, _ session: Int) -> ProgramPosition {
        ProgramPosition(cycle: cycle, week: week, sessionInWeek: session)
    }

    private func next(_ program: ProgramState, _ count: Int = 6) -> [ProgramPosition] {
        SessionQueue.upcoming(program, count: count, sessionsPerWeek: 3)
    }

    /// Does whichever workout is `offset` places away.
    private func doWorkout(_ offset: Int, _ program: inout ProgramState, _ context: ProgramContext) -> [String] {
        let position = ProgramEngine.position(of: program, offset: offset, sessionsPerWeek: context.daysPerWeek)
        let session = ProgramEngine.makeSession(position: position, program: program, context: context, quick: false)
        return ProgramEngine.apply(log: Fixture.complete(session), to: &program, context: context)
    }

    func testTradingTwoWorkouts() {
        var program = Fixture.program()
        XCTAssertEqual(next(program, 4), [at(1, 1, 0), at(1, 1, 1), at(1, 1, 2), at(1, 2, 0)])
        SessionQueue.swap(0, 2, in: &program, sessionsPerWeek: 3)
        XCTAssertEqual(next(program, 4), [at(1, 1, 2), at(1, 1, 1), at(1, 1, 0), at(1, 2, 0)])
        XCTAssertEqual(SessionQueue.earliest(program, sessionsPerWeek: 3), at(1, 1, 0))
        // Trading back leaves nothing behind.
        SessionQueue.swap(2, 0, in: &program, sessionsPerWeek: 3)
        XCTAssertNil(program.order)
        XCTAssertEqual(program, Fixture.program())
    }

    func testMovingAWorkoutBack() {
        var program = Fixture.program()
        SessionQueue.move(0, to: 2, in: &program, sessionsPerWeek: 3)
        XCTAssertEqual(next(program, 4), [at(1, 1, 1), at(1, 1, 2), at(1, 1, 0), at(1, 2, 0)])
        SessionQueue.move(2, to: 0, in: &program, sessionsPerWeek: 3)
        XCTAssertNil(program.order)
    }

    func testNamesAndWeightsFollowTheWorkout() {
        let context = Fixture.context()
        var program = Fixture.program()
        let planned = (0..<4).map { offset in
            ProgramEngine.makeSession(position: ProgramEngine.position(of: program, offset: offset, sessionsPerWeek: 3),
                                      program: program, context: context, quick: false)
        }
        SessionQueue.swap(1, 3, in: &program, sessionsPerWeek: 3)
        let switched = (0..<4).map { offset in
            ProgramEngine.makeSession(position: ProgramEngine.position(of: program, offset: offset, sessionsPerWeek: 3),
                                      program: program, context: context, quick: false)
        }
        XCTAssertEqual(switched, [planned[0], planned[3], planned[2], planned[1]])
    }

    func testAWeekEndsOnlyWhenEveryWorkoutIsDone() {
        let context = Fixture.context()
        var program = Fixture.program()
        // Next week's first workout goes before this week's last one.
        SessionQueue.swap(2, 3, in: &program, sessionsPerWeek: 3)
        XCTAssertTrue(doWorkout(0, &program, context).isEmpty)
        XCTAssertTrue(doWorkout(0, &program, context).isEmpty)
        XCTAssertTrue(doWorkout(0, &program, context).isEmpty, "week 1 still has a workout left")
        XCTAssertEqual(SessionQueue.earliest(program, sessionsPerWeek: 3), at(1, 1, 2))
        XCTAssertEqual(next(program, 2), [at(1, 1, 2), at(1, 2, 1)])
        XCTAssertTrue(doWorkout(0, &program, context).contains { $0.contains("Week 1 done") })
        XCTAssertNil(program.order)
        XCTAssertEqual(next(program, 1), [at(1, 2, 1)])
        XCTAssertEqual(program.totalCompleted, 4)
    }

    func testDoingALaterWorkoutTodayTakesItOutOfLine() {
        let context = Fixture.context()
        var program = Fixture.program()
        _ = doWorkout(2, &program, context)
        XCTAssertEqual(next(program, 3), [at(1, 1, 0), at(1, 1, 1), at(1, 2, 0)])
        XCTAssertEqual(program.totalCompleted, 1)
        // Logging the same one again doesn't move the program.
        let old = ProgramEngine.makeSession(position: at(1, 1, 2), program: program, context: context, quick: false)
        ProgramEngine.apply(log: Fixture.complete(old), to: &program, context: context)
        XCTAssertEqual(program.totalCompleted, 1)
        XCTAssertEqual(next(program, 3), [at(1, 1, 0), at(1, 1, 1), at(1, 2, 0)])
    }

    func testSwitchedAroundCycleStillRaisesTrainingMaxes() {
        let context = Fixture.context()
        var program = Fixture.program()
        var messages: [String] = []
        for index in 0..<12 {
            if index % 3 == 0 { SessionQueue.swap(0, 1, in: &program, sessionsPerWeek: 3) }
            messages += doWorkout(0, &program, context)
        }
        XCTAssertEqual(program.cycle, 2)
        XCTAssertNil(program.order)
        XCTAssertEqual(Units.displayWeight(program.trainingMax(.squat), .imperial), 190, accuracy: 0.01)
        XCTAssertEqual(messages.filter { $0.contains("Cycle 1 complete") }.count, 1)
    }

    func testCalisthenicsFollowsTheSameLine() {
        var program = Fixture.program()
        SessionQueue.swap(0, 1, in: &program, sessionsPerWeek: 3)
        let session = CalisthenicsProgramEngine.makeSession(
            position: ProgramEngine.position(of: program, offset: 0, sessionsPerWeek: 3), program: program,
            equipment: Equipment(), minutes: 30, quick: false)
        XCTAssertEqual(session.name, "Full Body B")
        CalisthenicsProgramEngine.apply(log: Fixture.complete(session), to: &program, sessionsPerWeek: 3)
        XCTAssertEqual(next(program, 2), [at(1, 1, 0), at(1, 1, 2)])
    }

    func testChangingTheNumberOfTrainingDays() {
        var program = Fixture.program()
        SessionQueue.swap(0, 1, in: &program, sessionsPerWeek: 3)
        // Until it's settled, a different week length ignores the old order and loses nothing.
        XCTAssertEqual(SessionQueue.upcoming(program, count: 2, sessionsPerWeek: 4), [at(1, 1, 0), at(1, 1, 1)])
        SessionQueue.fitToWeek(&program, sessionsPerWeek: 4)
        XCTAssertNil(program.order)
        XCTAssertEqual(ProgramEngine.position(of: program), at(1, 1, 0))

        // Three workouts into a four-day week, switching to two days: that week is done.
        program = Fixture.program()
        program.sessionInWeek = 3
        SessionQueue.fitToWeek(&program, sessionsPerWeek: 2)
        XCTAssertEqual(ProgramEngine.position(of: program), at(1, 2, 0))
        program.week = 4
        program.sessionInWeek = 2
        SessionQueue.fitToWeek(&program, sessionsPerWeek: 2)
        XCTAssertEqual(ProgramEngine.position(of: program), at(2, 1, 0))

        // The same number of days keeps your order.
        SessionQueue.swap(0, 1, in: &program, sessionsPerWeek: 2)
        let kept = program
        SessionQueue.fitToWeek(&program, sessionsPerWeek: 2)
        XCTAssertEqual(program, kept)
    }

    func testClosestOtherWorkouts() {
        let names = ["A", "B", "C", "A", "B", "C"]
        XCTAssertEqual(SessionQueue.alternatives(to: 0, names: names), [1, 2])
        XCTAssertEqual(SessionQueue.alternatives(to: 2, names: names), [1, 3])
        XCTAssertEqual(SessionQueue.alternatives(to: 1, names: ["A", "A", "A"]), [])
        XCTAssertEqual(SessionQueue.alternatives(to: 9, names: names), [])
    }

    /// However much gets switched around, every workout is done exactly once.
    func testNothingIsEverSkippedOrRepeated() {
        for seed in UInt64(1)...40 {
            var rng = SeededGenerator(seed: seed)
            let days = Int.random(in: 2...5, using: &rng)
            var program = ProgramState()
            var done: [ProgramPosition] = []
            for _ in 0..<80 {
                switch Int.random(in: 0..<4, using: &rng) {
                case 0:
                    SessionQueue.swap(Int.random(in: 0..<7, using: &rng), Int.random(in: 0..<7, using: &rng), in: &program, sessionsPerWeek: days)
                case 1:
                    SessionQueue.move(Int.random(in: 0..<7, using: &rng), to: Int.random(in: 0..<7, using: &rng), in: &program, sessionsPerWeek: days)
                default:
                    let place = Bool.random(using: &rng) ? 0 : Int.random(in: 0..<4, using: &rng)
                    let position = SessionQueue.upcoming(program, count: place + 1, sessionsPerWeek: days)[place]
                    XCTAssertTrue(SessionQueue.finish(position, in: &program, sessionsPerWeek: days))
                    XCTAssertFalse(SessionQueue.finish(position, in: &program, sessionsPerWeek: days), "seed \(seed)")
                    done.append(position)
                }
            }
            XCTAssertEqual(Set(done).count, done.count, "seed \(seed): something was repeated")
            // What's done plus what's still in line is the program, start to finish, with no holes.
            let waiting = SessionQueue.upcoming(program, count: 40, sessionsPerWeek: days)
            XCTAssertEqual(Set(waiting).count, waiting.count)
            let all = (done + waiting).sorted()
            var expected = ProgramPosition(cycle: 1, week: 1, sessionInWeek: 0)
            for position in all {
                XCTAssertEqual(position, expected, "seed \(seed)")
                expected = ProgramEngine.advance(expected, sessionsPerWeek: days)
            }
        }
    }
}

final class DayEditorTests: XCTestCase {
    private let calendar = Fixture.utcCalendar()
    /// A Monday, with the usual Monday/Wednesday/Friday schedule.
    private let monday = Fixture.date(2026, 12, 28)

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: monday)! }

    private func state() -> AppState {
        var state = AppState()
        state.program = Fixture.program()
        return state
    }

    /// The next `count` days as workout names, "-" for rest.
    private func week(_ state: AppState, _ count: Int = 8) -> [String] {
        DayEditor.upcomingDays(state, count: count, now: monday, calendar: calendar).map { day in
            guard let offset = day.sessionOffset else { return day.isCompleted ? "done" : "-" }
            let position = ProgramEngine.position(of: state.program, offset: offset, sessionsPerWeek: state.sessionsPerWeek)
            let name = ProgramEngine.sessionTitle(position: position, daysPerWeek: state.sessionsPerWeek).name
            return "\(name.suffix(1))\(position.week)"
        }
    }

    func testRestingShiftsTheWorkoutsBack() {
        var state = state()
        XCTAssertEqual(week(state), ["A1", "-", "B1", "-", "C1", "-", "-", "A2"])
        DayEditor.setWorkoutDay(false, on: day(2), in: &state, calendar: calendar)
        XCTAssertEqual(week(state), ["A1", "-", "-", "-", "B1", "-", "-", "C1"])
        XCTAssertEqual(state.dayOverrides, ["2026-12-30": false])
        // Switching back restores the usual week and forgets the change.
        DayEditor.setWorkoutDay(true, on: day(2), in: &state, calendar: calendar)
        XCTAssertEqual(week(state), ["A1", "-", "B1", "-", "C1", "-", "-", "A2"])
        XCTAssertTrue(state.dayOverrides.isEmpty)
        XCTAssertEqual(state.schedule, TrainingSchedule(), "the weekly schedule never changes")
    }

    func testTrainingOnARestDayBringsWorkoutsForward() {
        var state = state()
        DayEditor.setWorkoutDay(true, on: day(1), in: &state, calendar: calendar)
        XCTAssertEqual(week(state), ["A1", "B1", "C1", "-", "A2", "-", "-", "B2"])
    }

    func testMovingAWorkoutToARestDay() {
        var state = state()
        // Wednesday's workout to Saturday: Friday keeps its own.
        DayEditor.moveWorkout(from: day(2), to: day(5), in: &state, now: monday, calendar: calendar)
        XCTAssertEqual(week(state), ["A1", "-", "-", "-", "C1", "B1", "-", "A2"])
        // And back: everything is as it was.
        DayEditor.moveWorkout(from: day(5), to: day(2), in: &state, now: monday, calendar: calendar)
        XCTAssertEqual(week(state), ["A1", "-", "B1", "-", "C1", "-", "-", "A2"])
        XCTAssertEqual(state, self.state())
    }

    func testMovingAWorkoutEarlier() {
        var state = state()
        DayEditor.moveWorkout(from: day(4), to: day(1), in: &state, now: monday, calendar: calendar)
        XCTAssertEqual(week(state), ["A1", "C1", "B1", "-", "-", "-", "-", "A2"])
    }

    func testMovesThatMakeNoSenseDoNothing() {
        var state = state()
        let before = state
        DayEditor.moveWorkout(from: day(1), to: day(3), in: &state, now: monday, calendar: calendar) // rest to rest
        DayEditor.moveWorkout(from: day(0), to: day(2), in: &state, now: monday, calendar: calendar) // workout to workout
        DayEditor.moveWorkout(from: day(0), to: day(-1), in: &state, now: monday, calendar: calendar) // into the past
        XCTAssertEqual(state, before)
        // Already trained today: that day is taken.
        let session = Fixture.nextSession(state.program, Fixture.context())
        state.logs = [Fixture.complete(session, date: monday)]
        ProgramEngine.apply(log: state.logs[0], to: &state.program, context: Fixture.context())
        let trained = state
        DayEditor.moveWorkout(from: day(2), to: day(0), in: &state, now: monday, calendar: calendar)
        XCTAssertEqual(state, trained)
        XCTAssertEqual(week(state, 5), ["done", "-", "B1", "-", "C1"])
    }

    func testEverythingTogether() {
        var state = state()
        DayEditor.moveWorkout(from: day(0), to: day(1), in: &state, now: monday, calendar: calendar)
        SessionQueue.swap(1, 2, in: &state.program, sessionsPerWeek: 3)
        DayEditor.setWorkoutDay(true, on: day(6), in: &state, calendar: calendar)
        XCTAssertEqual(week(state), ["-", "A1", "C1", "-", "B1", "-", "A2", "B2"])
    }

    func testSwitchedDaysCountTowardTheWeek() {
        let logs = [Fixture.date(2026, 12, 28), Fixture.date(2026, 12, 30)].map { date in
            Fixture.complete(Fixture.nextSession(Fixture.program(), Fixture.context()), date: date)
        }
        let friday = Fixture.date(2027, 1, 1)
        func progress(_ overrides: [String: Bool]) -> (done: Int, planned: Int) {
            ScheduleEngine.weekProgress(logs: logs, schedule: TrainingSchedule(), overrides: overrides, now: friday, calendar: calendar)
        }
        func streak(_ overrides: [String: Bool]) -> Int {
            ScheduleEngine.weekStreak(logs: logs, schedule: TrainingSchedule(), overrides: overrides, now: friday, calendar: calendar)
        }
        XCTAssertEqual(progress([:]).planned, 3)
        XCTAssertEqual(streak([:]), 0)
        // Friday switched to rest: two workouts was the plan, and both are done.
        XCTAssertEqual(progress(["2027-01-01": false]).planned, 2)
        XCTAssertEqual(progress(["2027-01-01": false]).done, 2)
        XCTAssertEqual(streak(["2027-01-01": false]), 1)
        XCTAssertEqual(progress(["2027-01-02": true]).planned, 4)
    }

    func testAWeekOffNeitherBreaksNorGrowsTheStreak() {
        let dates = [14, 16, 18, 28, 30].map { Fixture.date(2026, 12, $0) } + [Fixture.date(2027, 1, 1)]
        let logs = dates.map { Fixture.complete(Fixture.nextSession(Fixture.program(), Fixture.context()), date: $0) }
        let holiday = ["2026-12-21": false, "2026-12-23": false, "2026-12-25": false]
        let now = Fixture.date(2027, 1, 2)
        XCTAssertEqual(ScheduleEngine.weekStreak(logs: logs, schedule: TrainingSchedule(), now: now, calendar: calendar), 1)
        XCTAssertEqual(ScheduleEngine.weekStreak(logs: logs, schedule: TrainingSchedule(), overrides: holiday, now: now, calendar: calendar), 2)
        // Weeks before you ever trained don't count, however the days are set.
        let quiet = Dictionary(uniqueKeysWithValues: (1...14).map { ("2026-12-\(String(format: "%02d", $0))", false) })
        XCTAssertEqual(ScheduleEngine.weekStreak(logs: [], schedule: TrainingSchedule(), overrides: quiet, now: Fixture.date(2026, 12, 15), calendar: calendar), 0)
    }

    func testOldChangesAreForgotten() {
        var state = state()
        state.dayOverrides = ["2025-11-30": true, "2026-12-01": false, "2027-01-04": false]
        DayEditor.prune(&state, now: monday, calendar: calendar)
        XCTAssertEqual(state.dayOverrides, ["2026-12-01": false, "2027-01-04": false])
    }
}
