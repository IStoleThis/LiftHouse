import XCTest
@testable import LiftHouseCore

final class ProgramEngineTests: XCTestCase {
    private func displayed(_ kg: Double?) -> Double {
        Units.displayWeight(kg ?? 0, .imperial).rounded()
    }

    func testTemplateCounts() {
        XCTAssertEqual(ProgramEngine.templates(daysPerWeek: 2).count, 2)
        XCTAssertEqual(ProgramEngine.templates(daysPerWeek: 3).count, 3)
        XCTAssertEqual(ProgramEngine.templates(daysPerWeek: 4).count, 4)
        XCTAssertEqual(ProgramEngine.templates(daysPerWeek: 5).count, 5)
    }


    func testPushPullLegsStrengthTemplatesRotateThreeMuscleGroups() {
        let templates = ProgramEngine.templates(daysPerWeek: 3, split: .pushPullLegs)
        XCTAssertEqual(templates.map(\.name), ["Push", "Pull", "Legs"])
        XCTAssertTrue(templates[0].focus.contains("Chest"))
        XCTAssertTrue(templates[1].focus.contains("Back"))
        XCTAssertTrue(templates[2].focus.contains("Quads"))
    }

    func testTwoDayPushPullLegsStrengthPlanIncludesLegsOnBothDays() {
        let templates = ProgramEngine.templates(daysPerWeek: 2, split: .pushPullLegs)
        XCTAssertEqual(templates.map(\.name), ["Push + Legs", "Pull + Legs"])
        for template in templates {
            XCTAssertTrue(template.blocks.contains { block in
                if case .main(.squat, _) = block { return true }
                if case .main(.deadlift, _) = block { return true }
                return false
            })
        }
    }

    func testMuscleGroupSplitCreatesFiveDistinctTrainingDays() {
        let templates = ProgramEngine.templates(daysPerWeek: 5, split: .muscleGroups)
        XCTAssertEqual(templates.map(\.name), ["Chest", "Back", "Legs", "Shoulders", "Arms & core"])
    }

    func testTrainingMaxIsNinetyPercent() {
        let program = Fixture.program()
        XCTAssertEqual(Units.displayWeight(program.trainingMax(.squat), .imperial), 180, accuracy: 0.01)
        XCTAssertEqual(program.working(.pullUps), 8)
    }

    func testWeekOneSquatWave() {
        let session = Fixture.nextSession(Fixture.program(), Fixture.context())
        let squat = session.blocks[0].exercises[0]
        XCTAssertEqual(squat.exerciseId, "back_squat")
        XCTAssertEqual(squat.sets.map { displayed($0.weightKg) }, [115, 135, 155])
        XCTAssertEqual(squat.sets.map { $0.reps }, [5, 5, 5])
        XCTAssertEqual(squat.sets.map { $0.isAmrap }, [false, false, true])
        XCTAssertEqual(squat.warmups.map { displayed($0.weightKg) }, [45, 70, 90, 110])
    }

    func testDeloadWeekHasNoMaxSetsOrFinisher() {
        var program = Fixture.program()
        program.week = 4
        let session = Fixture.nextSession(program, Fixture.context())
        XCTAssertTrue(session.isDeload)
        XCTAssertFalse(session.allExercises.flatMap { $0.sets }.contains { $0.isAmrap })
        XCTAssertFalse(session.blocks.contains { $0.kind == .finisher })
        XCTAssertEqual(session.blocks[0].exercises[0].sets.map { displayed($0.weightKg) }, [70, 90, 110])
    }

    func testSessionsFitTheTimeBudget() {
        for days in 2...5 {
            for minutes in [20, 30, 45] {
                var program = Fixture.program()
                for index in 0..<days {
                    program.sessionInWeek = index
                    let session = Fixture.nextSession(program, Fixture.context(days: days, minutes: minutes))
                    XCTAssertFalse(session.blocks.isEmpty)
                    // The first block is always kept, so very short budgets may run slightly over.
                    let limit = max(Int(Double(minutes) * 1.08) + 1, (session.blocks[0].estimatedSeconds + 180) / 60 + 1)
                    XCTAssertLessThanOrEqual(session.estimatedMinutes, limit, "\(days) days, \(minutes) min, \(session.name)")
                }
            }
        }
    }

    func testQuickVersionIsShort() {
        let session = Fixture.nextSession(Fixture.program(), Fixture.context(minutes: 45), quick: true)
        XCTAssertTrue(session.isQuick)
        XCTAssertLessThanOrEqual(session.blocks.count, 2)
        XCTAssertLessThanOrEqual(session.estimatedMinutes, 18)
    }

    func testPositionAdvancesThroughWeeksAndCycles() {
        var position = ProgramPosition(cycle: 1, week: 1, sessionInWeek: 0)
        for _ in 0..<3 { position = ProgramEngine.advance(position, sessionsPerWeek: 3) }
        XCTAssertEqual(position, ProgramPosition(cycle: 1, week: 2, sessionInWeek: 0))
        for _ in 0..<9 { position = ProgramEngine.advance(position, sessionsPerWeek: 3) }
        XCTAssertEqual(position, ProgramPosition(cycle: 2, week: 1, sessionInWeek: 0))
    }

    func testFullCycleRaisesTrainingMaxes() {
        var program = Fixture.program()
        let context = Fixture.context()
        var messages: [String] = []
        for _ in 0..<12 {
            let session = Fixture.nextSession(program, context)
            messages += ProgramEngine.apply(log: Fixture.complete(session), to: &program, context: context)
        }
        XCTAssertEqual(program.cycle, 2)
        XCTAssertEqual(program.week, 1)
        XCTAssertEqual(program.sessionInWeek, 0)
        XCTAssertEqual(Units.displayWeight(program.trainingMax(.squat), .imperial), 190, accuracy: 0.01)
        XCTAssertEqual(Units.displayWeight(program.trainingMax(.bench), .imperial), 140, accuracy: 0.01)
        XCTAssertTrue(messages.contains { $0.contains("Cycle 1 complete") })
        // Pull-ups: +0.5 per completed non-deload session (9 of them).
        XCTAssertEqual(program.working(.pullUps), 12.5, accuracy: 0.001)
        XCTAssertEqual(program.totalCompleted, 12)
    }

    func testMissedTopSetsResetTrainingMax() {
        var program = Fixture.program()
        let context = Fixture.context()
        for _ in 0..<12 {
            let session = Fixture.nextSession(program, context)
            ProgramEngine.apply(log: Fixture.complete(session, amrapBonus: -2), to: &program, context: context)
        }
        XCTAssertEqual(Units.displayWeight(program.trainingMax(.squat), .imperial), 162, accuracy: 0.01)
    }

    func testTwoHardSessionsLightenTheNextOne() {
        var program = Fixture.program()
        let context = Fixture.context()
        var session = Fixture.nextSession(program, context)
        ProgramEngine.apply(log: Fixture.complete(session, feedback: .tooMuch), to: &program, context: context)
        XCTAssertFalse(program.lightenNext)
        session = Fixture.nextSession(program, context)
        ProgramEngine.apply(log: Fixture.complete(session, feedback: .tooMuch), to: &program, context: context)
        XCTAssertTrue(program.lightenNext)

        session = Fixture.nextSession(program, context)
        XCTAssertTrue(session.isLightened)
        XCTAssertFalse(session.allExercises.flatMap { $0.sets }.contains { $0.isAmrap })
        ProgramEngine.apply(log: Fixture.complete(session, feedback: .good), to: &program, context: context)
        XCTAssertFalse(program.lightenNext)
    }

    func testAccessoryRepsProgress() {
        var program = Fixture.program()
        let context = Fixture.context(days: 4)
        program.sessionInWeek = 1 // Lower A: Bulgarian split squats
        let session = Fixture.nextSession(program, context)
        let split = session.allExercises.first { $0.exerciseId == "split_squat" }
        XCTAssertNotNil(split)
        XCTAssertEqual(split?.sets.first?.reps, 8)
        ProgramEngine.apply(log: Fixture.complete(session), to: &program, context: context)
        XCTAssertEqual(program.accessories["split_squat"]?.reps, 9)
    }

    func testNoRackSwapsSquatAndBench() {
        var equipment = Equipment()
        equipment.rack = false
        let program = Fixture.program(equipment: equipment)
        let session = Fixture.nextSession(program, Fixture.context(equipment: equipment))
        let ids = session.allExercises.map { $0.exerciseId }
        XCTAssertFalse(ids.contains("back_squat"))
        XCTAssertFalse(ids.contains("bench_press"))
        XCTAssertTrue(ids.contains("goblet_squat"))
    }

    func testNoBarbellMeansNoBarbellExercises() {
        var equipment = Equipment()
        equipment.barbell = false
        let program = Fixture.program(equipment: equipment)
        for index in 0..<3 {
            var state = program
            state.sessionInWeek = index
            let session = Fixture.nextSession(state, Fixture.context(equipment: equipment))
            XCTAssertFalse(session.allExercises.contains { $0.isBarbell }, session.name)
            XCTAssertFalse(session.blocks.isEmpty)
        }
    }

    func testBeginnerPullUpProgressions() {
        var strength = Fixture.strength()
        strength.setReps(0, for: .pullUps)
        strength.setReps(3, for: .pushUps)
        let program = ProgramEngine.startProgram(strength: strength, bodyWeightKg: Fixture.lb(180), equipment: Equipment())
        let session = Fixture.nextSession(program, Fixture.context())
        let ids = session.allExercises.map { $0.exerciseId }
        XCTAssertTrue(ids.contains("pull_up_negative"))
        var second = program
        second.sessionInWeek = 1
        let sessionB = Fixture.nextSession(second, Fixture.context())
        XCTAssertTrue(sessionB.allExercises.contains { $0.exerciseId == "incline_push_up" })
    }

    func testBulkAddsBackOffSets() {
        let session = Fixture.nextSession(Fixture.program(), Fixture.context(minutes: 60, goal: .bulk))
        let squat = session.blocks[0].exercises[0]
        XCTAssertEqual(squat.sets.filter { $0.note == "Back-off" }.count, 2)
    }

    func testSetSummaryText() {
        let session = Fixture.nextSession(Fixture.program(), Fixture.context())
        let summary = ProgramEngine.setSummary(session.blocks[0].exercises[0], units: .imperial)
        XCTAssertEqual(summary, "5 · 5 · 5+ @ 115–155 lb")
    }
}
