import Foundation

struct ExerciseInfo: Equatable {
    let id: String
    let name: String
    let cues: [String]
    let perSide: Bool
}

enum ExerciseCatalog {
    private static func make(_ id: String, _ name: String, perSide: Bool = false, _ cues: [String]) -> ExerciseInfo {
        ExerciseInfo(id: id, name: name, cues: cues, perSide: perSide)
    }

    static let all: [String: ExerciseInfo] = {
        let list: [ExerciseInfo] = [
            make("back_squat", "Back Squat", ["Brace your core before each rep", "Hips and knees bend together; knees track over your toes", "Reach parallel or a little below", "Drive up through mid-foot, chest up"]),
            make("bench_press", "Bench Press", ["Shoulder blades squeezed, feet planted", "Lower to mid-chest with elbows about 45°", "Press up and slightly back", "No spotter: set the safeties and stop 1-2 reps before failure"]),
            make("floor_press", "Barbell Floor Press", ["Lie on the floor with knees bent", "Lower until your upper arms touch the floor, pause", "Press to lockout"]),
            make("deadlift", "Deadlift", ["Bar over mid-foot, shins close", "Flat back, chest up, pull the slack out of the bar", "Push the floor away, then drive your hips forward", "Lower under control"]),
            make("overhead_press", "Overhead Press", ["Grip just outside your shoulders", "Squeeze glutes, ribs down", "Press straight up and move your head through at the top"]),
            make("barbell_row", "Barbell Row", ["Hinge to about 45° with a flat back", "Pull the bar to your lower ribs", "Squeeze your shoulder blades, lower under control"]),
            make("romanian_deadlift", "Romanian Deadlift", ["Soft knees, push your hips back", "Slide the bar down your thighs to mid-shin", "Feel the hamstring stretch, then drive your hips forward"]),
            make("pull_up", "Pull-ups", ["Start from a dead hang, palms facing away", "Pull your chest toward the bar, elbows down", "Lower all the way under control"]),
            make("chin_up", "Chin-ups", ["Palms facing you, shoulder-width", "Pull until your chin clears the bar", "Full hang at the bottom"]),
            make("pull_up_negative", "Pull-up Negatives", ["Jump or step up so your chin is over the bar", "Lower yourself on a slow 5-count", "Reset and repeat"]),
            make("pull_up_cluster", "Pull-up Clusters", ["Do the listed reps, rest 20-30 seconds, repeat", "Stop each mini-set with a rep left in the tank"]),
            make("weighted_pull_up", "Weighted Pull-ups", ["Hold a dumbbell between your feet", "Same strict form as regular pull-ups"]),
            make("ring_row", "Ring Rows", ["Body straight like a plank, heels down", "Pull the rings to your ribs", "Walk your feet forward to make it harder"]),
            make("feet_elevated_ring_row", "Feet-Elevated Ring Rows", ["Feet on the bench, body straight", "Pull the rings to your ribs and squeeze"]),
            make("push_up", "Push-ups", ["Hands under shoulders, body straight", "Lower until your chest is a fist from the floor", "Elbows about 45° from your body"]),
            make("incline_push_up", "Incline Push-ups", ["Hands on the bench or a sturdy counter", "Straight line from head to heels", "Lower your chest to the edge"]),
            make("ring_push_up", "Ring Push-ups", ["Rings a few inches off the floor", "Keep the rings close to your body", "Turn your hands out slightly at the top"]),
            make("feet_elevated_push_up", "Feet-Elevated Push-ups", ["Feet on the bench, hands on the floor", "Body straight, chest toward the floor"]),
            make("ring_dip", "Ring Dips", ["Start supported with straight arms, rings by your hips", "Lower until your shoulders dip just below your elbows", "Press back up with the rings close"]),
            make("bench_dip", "Bench Dips", ["Hands on the bench edge, fingers forward", "Lower until your upper arms are parallel to the floor", "Skip these if your shoulders complain"]),
            make("close_grip_push_up", "Close-Grip Push-ups", ["Hands under your chest", "Elbows brush your ribs on the way down"]),
            make("dead_bug", "Dead Bugs", perSide: true, ["Low back pressed into the floor", "Slowly extend the opposite arm and leg", "Exhale as you reach"]),
            make("plank", "Plank", ["Elbows under shoulders", "Squeeze your glutes and brace", "Straight line from head to heels"]),
            make("hanging_knee_raise", "Hanging Knee Raises", ["Dead hang with active shoulders", "Bring your knees to your chest without swinging", "Lower slowly"]),
            make("hanging_leg_raise", "Hanging Leg Raises", ["Straight legs, no swinging", "Raise your feet to hip height or higher", "Lower on a 2-count"]),
            make("ring_fallout", "Ring Fallouts", ["Kneel holding the rings with straight arms", "Let the rings roll forward while you stay hollow", "Pull back with your abs, not your hips"]),
            make("weighted_situp", "Weighted Sit-ups", ["Hold the kettlebell at your chest", "Sit up tall, lower slowly"]),
            make("air_squat", "Air Squats", ["Feet shoulder-width", "Sit back and down to parallel", "Stand tall and squeeze your glutes"]),
            make("kb_swing", "Kettlebell Swings", ["Hinge at the hips; it's not a squat", "Snap your hips forward so the bell floats to chest height", "Arms are just ropes"]),
            make("goblet_squat", "Goblet Squats", ["Hold the bell at your chest", "Elbows inside your knees at the bottom", "Chest up, drive through mid-foot"]),
            make("kb_row", "One-Arm Kettlebell Rows", perSide: true, ["One hand and knee on the bench", "Pull the bell to your hip", "Don't twist your torso"]),
            make("db_lateral_raise", "Lateral Raises", ["Slight bend in the elbows", "Raise to shoulder height", "Lower on a 2-count"]),
            make("db_curl", "Dumbbell Curls", ["Elbows pinned to your sides", "Curl, squeeze, lower slowly"]),
            make("db_overhead_extension", "Overhead Triceps Extension", ["Hold one dumbbell overhead with both hands", "Lower behind your head, elbows pointing forward", "Extend fully"]),
            make("split_squat", "Bulgarian Split Squats", perSide: true, ["Back foot on the bench", "Drop your back knee straight down", "Front heel stays planted"]),
            make("reverse_lunge", "Reverse Lunges", perSide: true, ["Step back and lower the back knee", "Push through the front heel to return"]),
            make("ring_face_pull", "Ring Face Pulls", ["Lean back holding the rings", "Pull toward your forehead with elbows high", "Squeeze your upper back"]),
            make("glute_bridge", "Glute Bridges", ["Feet flat, knees bent", "Drive your hips up and squeeze", "Pause one second at the top"]),
            make("dead_hang", "Dead Hang", ["Hang with straight arms", "Relax and breathe; great for shoulders and grip"]),
            make("burpee", "Burpees", ["Chest to the floor, jump at the top", "Steady pace beats sprinting and stopping"]),
            make("pike_push_up", "Pike Push-ups", ["Start in an inverted V with hips high", "Lower the crown of your head toward the floor", "Press the floor away without flaring your elbows"]),
            make("reverse_lunge_bw", "Reverse Lunges", perSide: true, ["Step back softly and lower under control", "Keep your front knee tracking over your toes", "Push through the front foot to stand"]),
            make("single_leg_glute_bridge", "Single-Leg Glute Bridges", perSide: true, ["Keep hips level", "Drive through the planted heel", "Pause and squeeze at the top"]),
            make("hollow_hold", "Hollow Body Hold", ["Press your lower back into the floor", "Keep ribs tucked and legs extended", "Bend knees to make the hold easier"]),
            make("superman", "Superman Raises", ["Lie face down with arms extended", "Lift arms and legs gently", "Pause briefly, then lower with control"]),
            make("scapular_pull_up", "Scapular Pull-ups", ["Hang with straight elbows", "Pull shoulder blades down away from ears", "Relax slowly without bending elbows"])
        ]
        var map: [String: ExerciseInfo] = [:]
        for item in list { map[item.id] = item }
        return map
    }()

    static func info(_ id: String) -> ExerciseInfo {
        all[id] ?? ExerciseInfo(id: id, name: id.replacingOccurrences(of: "_", with: " ").capitalized, cues: [], perSide: false)
    }
}

struct PlannedSet: Codable, Equatable, Identifiable {
    var id: String
    var reps: Int
    var seconds: Int?
    var weightKg: Double?
    var isAmrap: Bool = false
    var perSide: Bool = false
    var note: String?
}

struct PlannedExercise: Codable, Equatable, Identifiable {
    var id: String
    var exerciseId: String
    var name: String
    var cues: [String]
    var warmups: [PlannedSet]
    var sets: [PlannedSet]
    /// "bw:pullUps", "acc:kb_swing", "bar:romanian_deadlift" or "main:squat".
    var progressKey: String?
    var isBarbell: Bool
    var note: String?
}

enum BlockKind: String, Codable {
    case main
    case superset
    case straight
    case finisher
}

struct WorkoutBlock: Codable, Equatable, Identifiable {
    var id: String
    var kind: BlockKind
    var title: String
    var note: String?
    var exercises: [PlannedExercise]
    var restSeconds: Int
    var estimatedSeconds: Int
}

struct PlannedSession: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var focus: String
    var cycle: Int
    var week: Int
    var sessionInWeek: Int
    var isDeload: Bool
    var isLightened: Bool
    var isQuick: Bool
    var warmup: [String]
    var blocks: [WorkoutBlock]
    var skippedBlocks: [String]
    var estimatedMinutes: Int

    var weekLabel: String { ProgramEngine.weekLabel(week) }
    var allExercises: [PlannedExercise] { blocks.flatMap { $0.exercises } }
}

enum Feedback: String, Codable, CaseIterable, Identifiable {
    case easy
    case good
    case hard
    case tooMuch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .easy: return "Easy"
        case .good: return "Just right"
        case .hard: return "Hard"
        case .tooMuch: return "Too much"
        }
    }

    var emoji: String {
        switch self {
        case .easy: return "😌"
        case .good: return "💪"
        case .hard: return "😮‍💨"
        case .tooMuch: return "🥵"
        }
    }
}

struct SetResult: Codable, Equatable {
    var setId: String
    /// `PlannedExercise.id` within the session.
    var exerciseId: String
    var targetReps: Int
    var reps: Int
    var weightKg: Double?
    var completed: Bool
}

struct SessionLog: Codable, Equatable, Identifiable {
    var id: UUID
    var date: Date
    var durationSeconds: Int
    var feedback: Feedback
    var session: PlannedSession
    var results: [SetResult]

    var completedSets: Int { results.filter { $0.completed }.count }
}

struct AccessoryProgress: Codable, Equatable {
    var reps: Int
    var weightKg: Double?
}

struct AmrapEntry: Codable, Equatable {
    var lift: String
    var cycle: Int
    var week: Int
    var weightKg: Double
    var targetReps: Int
    var reps: Int
}

/// Where a workout sits in the program.
struct ProgramPosition: Codable, Hashable, Comparable {
    var cycle: Int
    var week: Int
    var sessionInWeek: Int

    static func < (lhs: ProgramPosition, rhs: ProgramPosition) -> Bool {
        (lhs.cycle, lhs.week, lhs.sessionInWeek) < (rhs.cycle, rhs.week, rhs.sessionInWeek)
    }
}

/// Upcoming workouts you've put in a different order than the program's own.
struct SessionOrder: Codable, Equatable {
    /// The number of training days this order was made for.
    var sessionsPerWeek: Int
    var positions: [ProgramPosition]
}

struct ProgramState: Codable, Equatable {
    /// `cycle`, `week` and `sessionInWeek` are the next workout, or the first one after `order` when that's set.
    var cycle = 1
    var week = 1
    var sessionInWeek = 0
    /// Set while you have workouts switched around. Optional so older saves still load. See `SessionQueue`.
    var order: SessionOrder?
    /// Keyed by `Lift.rawValue`.
    var trainingMaxKg: [String: Double] = [:]
    /// Reps you could do in one set right now, keyed by `BodyweightTest.rawValue`.
    var workingMax: [String: Double] = [:]
    /// Keyed by exercise id.
    var accessories: [String: AccessoryProgress] = [:]
    var amraps: [AmrapEntry] = []
    var recentFeedback: [Feedback] = []
    var lightenNext = false
    var totalCompleted = 0

    func trainingMax(_ lift: Lift) -> Double { trainingMaxKg[lift.rawValue] ?? 0 }
    func working(_ test: BodyweightTest) -> Double { workingMax[test.rawValue] ?? 0 }
}

struct WeightEntry: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var date: Date
    var kg: Double
}

struct RecoveryItem: Equatable, Identifiable {
    var id: String { name }
    let name: String
    let detail: String
}
