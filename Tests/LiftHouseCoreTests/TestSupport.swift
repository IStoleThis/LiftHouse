import Foundation
@testable import LiftHouseCore

enum Fixture {
    static let db = FoodDatabase.bundled()

    static func lb(_ pounds: Double) -> Double { Units.kilograms(fromDisplay: pounds, .imperial) }

    static func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 1
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return utcCalendar().date(from: components)!
    }

    static func strength() -> StrengthProfile {
        var strength = StrengthProfile()
        strength.setOneRepMax(lb(200), for: .squat)
        strength.setOneRepMax(lb(150), for: .bench)
        strength.setOneRepMax(lb(250), for: .deadlift)
        strength.setOneRepMax(lb(100), for: .overheadPress)
        strength.setOneRepMax(lb(135), for: .row)
        strength.setReps(8, for: .pullUps)
        strength.setReps(25, for: .pushUps)
        strength.setReps(30, for: .sitUps)
        strength.setReps(40, for: .squats)
        return strength
    }

    static func profile(goal: Goal = .maintain) -> BodyProfile {
        var profile = BodyProfile()
        profile.sex = .male
        profile.age = 30
        profile.heightCm = 177.8
        profile.weightKg = 81.6
        profile.activity = .light
        profile.goal = goal
        return profile
    }

    static func context(days: Int = 3, minutes: Int = 30, goal: Goal = .maintain,
                        equipment: Equipment = Equipment()) -> ProgramContext {
        ProgramContext(equipment: equipment, goal: goal, units: .imperial, sessionMinutes: minutes, daysPerWeek: days)
    }

    static func program(equipment: Equipment = Equipment()) -> ProgramState {
        ProgramEngine.startProgram(strength: strength(), bodyWeightKg: lb(180), equipment: equipment)
    }

    /// Logs every set as done. AMRAP sets get `amrapBonus` reps over the minimum.
    static func complete(_ session: PlannedSession, amrapBonus: Int = 2, feedback: Feedback = .good,
                         date: Date = Date()) -> SessionLog {
        var results: [SetResult] = []
        for exercise in session.allExercises {
            for set in exercise.sets {
                let target = set.seconds ?? set.reps
                results.append(SetResult(setId: set.id, exerciseId: exercise.id, targetReps: target,
                                         reps: set.isAmrap ? max(0, set.reps + amrapBonus) : target,
                                         weightKg: set.weightKg, completed: true))
            }
        }
        return SessionLog(id: UUID(), date: date, durationSeconds: 1800, feedback: feedback,
                          session: session, results: results)
    }

    static func nextSession(_ program: ProgramState, _ context: ProgramContext, quick: Bool = false) -> PlannedSession {
        let position = ProgramEngine.position(of: program, offset: 0, sessionsPerWeek: context.daysPerWeek)
        return ProgramEngine.makeSession(position: position, program: program, context: context, quick: quick)
    }
}
