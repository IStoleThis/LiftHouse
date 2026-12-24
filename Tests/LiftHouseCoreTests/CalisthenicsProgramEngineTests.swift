import XCTest
@testable import LiftHouseCore

final class CalisthenicsProgramEngineTests: XCTestCase {
    func testEveryGeneratedExerciseIsUnweighted() {
        let program = ProgramEngine.startProgram(strength: StrengthProfile(), bodyWeightKg: 75, equipment: Equipment())
        for day in 0..<3 {
            var state = program
            state.sessionInWeek = day
            let session = CalisthenicsProgramEngine.makeSession(
                position: ProgramEngine.position(of: state),
                program: state,
                equipment: Equipment(),
                minutes: 45,
                quick: false
            )
            XCTAssertFalse(session.allExercises.isEmpty)
            XCTAssertTrue(session.allExercises.allSatisfy { !$0.isBarbell })
            XCTAssertTrue(session.allExercises.flatMap(\.sets).allSatisfy { $0.weightKg == nil })
            XCTAssertTrue(session.allExercises.allSatisfy { $0.warmups.isEmpty })
        }
    }

    func testNoPullUpBarOrRingsUsesFloorAlternatives() {
        var equipment = Equipment()
        equipment.pullUpBar = false
        equipment.rings = false
        let program = ProgramEngine.startProgram(strength: StrengthProfile(), bodyWeightKg: 75, equipment: equipment)
        let session = CalisthenicsProgramEngine.makeSession(
            position: ProgramEngine.position(of: program),
            program: program,
            equipment: equipment,
            minutes: 45,
            quick: false
        )
        XCTAssertFalse(session.allExercises.contains { ["pull_up_negative", "scapular_pull_up", "ring_row", "pull_up"].contains($0.exerciseId) })
        XCTAssertTrue(session.allExercises.contains { $0.exerciseId == "superman" })
    }

    func testCalisthenicsProgressesAfterAllSetsAreCompleted() {
        var program = ProgramEngine.startProgram(strength: StrengthProfile(), bodyWeightKg: 75, equipment: Equipment())
        let session = CalisthenicsProgramEngine.makeSession(
            position: ProgramEngine.position(of: program),
            program: program,
            equipment: Equipment(),
            minutes: 45,
            quick: false
        )
        let results = session.allExercises.flatMap { exercise in
            exercise.sets.map { set in
                SetResult(setId: set.id, exerciseId: exercise.id,
                          targetReps: set.seconds ?? set.reps,
                          reps: set.seconds ?? set.reps, weightKg: nil, completed: true)
            }
        }
        let log = SessionLog(id: UUID(), date: Date(), durationSeconds: 1800,
                             feedback: .good, session: session, results: results)
        CalisthenicsProgramEngine.apply(log: log, to: &program, sessionsPerWeek: 3)
        XCTAssertEqual(program.totalCompleted, 1)
        XCTAssertEqual(program.week, 1)
        XCTAssertEqual(program.sessionInWeek, 1)
        XCTAssertGreaterThan(program.working(.pushUps), 0)
    }
}
