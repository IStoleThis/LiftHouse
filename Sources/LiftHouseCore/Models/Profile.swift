import Foundation

enum TrainingMode: String, Codable, CaseIterable, Identifiable {
    case strength
    case calisthenics

    var id: String { rawValue }
    var title: String { self == .strength ? "Strength training" : "Calisthenics only" }
    var detail: String {
        self == .strength
            ? "Barbell, dumbbell and bodyweight workouts."
            : "Bodyweight exercises only. No barbells, dumbbells or weighted movements."
    }
}

enum Sex: String, Codable, CaseIterable, Identifiable {
    case male
    case female

    var id: String { rawValue }
    var title: String { self == .male ? "Male" : "Female" }
}

enum Goal: String, Codable, CaseIterable, Identifiable {
    case cut
    case maintain
    case bulk

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cut: return "Cut"
        case .maintain: return "Maintain"
        case .bulk: return "Bulk"
        }
    }

    var detail: String {
        switch self {
        case .cut: return "Lose fat while keeping your strength"
        case .maintain: return "Same weight, slowly build muscle"
        case .bulk: return "Gain muscle with a small calorie surplus"
        }
    }
}

enum ActivityLevel: String, Codable, CaseIterable, Identifiable {
    case sedentary
    case light
    case moderate
    case active

    var id: String { rawValue }

    var multiplier: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .active: return 1.725
        }
    }

    var title: String {
        switch self {
        case .sedentary: return "Mostly sitting"
        case .light: return "Lightly active"
        case .moderate: return "Moderately active"
        case .active: return "Very active"
        }
    }

    var detail: String {
        switch self {
        case .sedentary: return "Desk job, few steps, workouts not counted"
        case .light: return "Desk job plus these workouts"
        case .moderate: return "On your feet a lot plus workouts"
        case .active: return "Physical job plus workouts"
        }
    }
}

struct BodyProfile: Codable, Equatable {
    var name: String = ""
    var sex: Sex = .male
    var age: Int = 30
    var heightCm: Double = 177.8
    var weightKg: Double = 81.6
    var goal: Goal = .maintain
    var activity: ActivityLevel = .light
}

enum Lift: String, Codable, CaseIterable, Identifiable {
    case squat
    case bench
    case deadlift
    case overheadPress
    case row

    var id: String { rawValue }

    var name: String {
        switch self {
        case .squat: return "Back Squat"
        case .bench: return "Bench Press"
        case .deadlift: return "Deadlift"
        case .overheadPress: return "Overhead Press"
        case .row: return "Barbell Row"
        }
    }

    var shortName: String {
        switch self {
        case .squat: return "Squat"
        case .bench: return "Bench"
        case .deadlift: return "Deadlift"
        case .overheadPress: return "Press"
        case .row: return "Row"
        }
    }

    var isLowerBody: Bool { self == .squat || self == .deadlift }

    /// Conservative starting estimate (fraction of body weight) used when the user
    /// doesn't know a max. The first cycle's top sets correct it quickly.
    var bodyweightEstimate: Double {
        switch self {
        case .squat: return 0.75
        case .bench: return 0.6
        case .deadlift: return 1.0
        case .overheadPress: return 0.4
        case .row: return 0.5
        }
    }

    /// Training-max increase after a successful cycle.
    func increment(_ system: UnitSystem) -> Double {
        let display: Double
        if system == .imperial {
            display = isLowerBody ? 10 : 5
        } else {
            display = isLowerBody ? 5 : 2.5
        }
        return Units.kilograms(fromDisplay: display, system)
    }
}

enum BodyweightTest: String, Codable, CaseIterable, Identifiable {
    case pullUps
    case pushUps
    case sitUps
    case squats

    var id: String { rawValue }

    var name: String {
        switch self {
        case .pullUps: return "Pull-ups"
        case .pushUps: return "Push-ups"
        case .sitUps: return "Sit-ups"
        case .squats: return "Bodyweight squats"
        }
    }

    var prompt: String {
        switch self {
        case .pullUps: return "Strict pull-ups from a dead hang, one set"
        case .pushUps: return "Full push-ups, chest to fist height, one set"
        case .sitUps: return "Sit-ups in one set (or in 1 minute)"
        case .squats: return "Bodyweight squats to parallel, one set"
        }
    }

    var maxAllowed: Int {
        switch self {
        case .pullUps: return 60
        case .pushUps: return 150
        case .sitUps: return 200
        case .squats: return 300
        }
    }

    /// How much the working max grows after a fully completed session.
    var progressionStep: Double {
        switch self {
        case .pullUps: return 0.5
        case .pushUps: return 1
        case .sitUps: return 1.5
        case .squats: return 2
        }
    }
}

struct StrengthProfile: Codable, Equatable {
    /// Keyed by `Lift.rawValue`. 0 or missing means "unknown".
    var oneRepMaxKg: [String: Double] = [:]
    /// Keyed by `BodyweightTest.rawValue`.
    var maxReps: [String: Int] = [:]

    func oneRepMax(_ lift: Lift) -> Double { oneRepMaxKg[lift.rawValue] ?? 0 }

    mutating func setOneRepMax(_ kg: Double, for lift: Lift) {
        oneRepMaxKg[lift.rawValue] = max(0, kg)
    }

    func reps(_ test: BodyweightTest) -> Int { maxReps[test.rawValue] ?? 0 }

    mutating func setReps(_ reps: Int, for test: BodyweightTest) {
        maxReps[test.rawValue] = min(max(0, reps), test.maxAllowed)
    }

    /// 1RM to plan from: the entered max, or a conservative body-weight estimate.
    func effectiveOneRepMax(_ lift: Lift, bodyWeightKg: Double) -> Double {
        let entered = oneRepMax(lift)
        if entered > 0 { return entered }
        if lift == .row {
            let bench = oneRepMax(.bench)
            if bench > 0 { return bench * 0.8 }
        }
        return bodyWeightKg * lift.bodyweightEstimate
    }

    /// Epley estimate, capped at 12 reps because it gets unreliable past that.
    static func estimateOneRepMax(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        if reps == 1 { return weight }
        return weight * (1 + Double(min(reps, 12)) / 30)
    }
}

struct Equipment: Codable, Equatable {
    var barbell = true
    var barKg = 20.4117
    var rack = true
    var bench = true
    var pullUpBar = true
    var rings = true
    var kettlebell = true
    var kettlebellKg = 15.8757
    var dumbbells = true
    var dumbbellKg = 6.80389
}

enum WorkoutSplit: String, Codable, CaseIterable, Identifiable {
    case fullBody
    case upperLower
    case pushPullLegs
    case muscleGroups

    var id: String { rawValue }
    var title: String {
        switch self {
        case .fullBody: return "Full body"
        case .upperLower: return "Upper / Lower"
        case .pushPullLegs: return "Push / Pull / Legs"
        case .muscleGroups: return "Muscle groups"
        }
    }
    var detail: String {
        switch self {
        case .fullBody: return "Train your whole body each workout."
        case .upperLower: return "Alternate upper-body and lower-body days."
        case .pushPullLegs: return "Push muscles, pull muscles, then legs."
        case .muscleGroups: return "Give chest, back, legs, shoulders and arms their own focus."
        }
    }
}

struct TrainingSchedule: Codable, Equatable {
    /// Calendar weekdays: 1 = Sunday ... 7 = Saturday.
    var workoutWeekdays: Set<Int> = [2, 4, 6]
    var sessionMinutes: Int = 30
    /// Optional for backward compatibility with existing saved schedules.
    var workoutSplit: WorkoutSplit? = nil
    var selectedSplit: WorkoutSplit { workoutSplit ?? .fullBody }
    var remindersOn = true
    var reminderHour = 17
    var reminderMinute = 30
    var restDayReminders = true
    var shoppingReminderOn = true
    var shoppingWeekday = 1

    var daysPerWeek: Int { workoutWeekdays.count }

    static let allowedDays = 2...5
    static let sessionLengths = [20, 30, 45, 60]
}

struct Household: Codable, Equatable {
    /// People eating with you, not counting you.
    var adults = 0
    var kids = 0
    var kidPortion = 0.6
    var shareBreakfast = true
    var shareLunch = true
    var shareDinner = true
    var leftoversForLunch = false
    var includeSnack = true
    var weeklyBudget: Double = 120

    /// Standard servings the rest of the household eats at a shared meal.
    var otherServings: Double { Double(adults) + Double(kids) * kidPortion }

    func shares(_ slot: MealSlot) -> Bool {
        switch slot {
        case .breakfast: return shareBreakfast
        case .lunch: return shareLunch
        case .dinner: return shareDinner
        case .snack: return false
        }
    }

    var peopleSummary: String {
        var parts = ["You"]
        if adults > 0 { parts.append("\(adults) adult\(adults == 1 ? "" : "s")") }
        if kids > 0 { parts.append("\(kids) kid\(kids == 1 ? "" : "s")") }
        return parts.joined(separator: " + ")
    }
}
