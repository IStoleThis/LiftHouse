import Foundation

/// A bodyweight-only program. It deliberately never creates weighted sets or
/// selects barbell, dumbbell, kettlebell, or weighted calisthenics movements.
enum CalisthenicsProgramEngine {
    private struct Move {
        let id: String
        let key: String
        let reps: Int
        let seconds: Int?
        let perSide: Bool
    }

    private static let plans: [[Move]] = [
        [
            Move(id: "push_up", key: "pushUps", reps: 8, seconds: nil, perSide: false),
            Move(id: "pull_up_negative", key: "pullUps", reps: 3, seconds: nil, perSide: false),
            Move(id: "air_squat", key: "squats", reps: 12, seconds: nil, perSide: false),
            Move(id: "plank", key: "sitUps", reps: 0, seconds: 25, perSide: false)
        ],
        [
            Move(id: "reverse_lunge_bw", key: "squats", reps: 8, seconds: nil, perSide: true),
            Move(id: "ring_row", key: "pullUps", reps: 8, seconds: nil, perSide: false),
            Move(id: "pike_push_up", key: "pushUps", reps: 5, seconds: nil, perSide: false),
            Move(id: "single_leg_glute_bridge", key: "squats", reps: 10, seconds: nil, perSide: true),
            Move(id: "hollow_hold", key: "sitUps", reps: 0, seconds: 20, perSide: false)
        ],
        [
            Move(id: "incline_push_up", key: "pushUps", reps: 10, seconds: nil, perSide: false),
            Move(id: "scapular_pull_up", key: "pullUps", reps: 6, seconds: nil, perSide: false),
            Move(id: "split_squat", key: "squats", reps: 8, seconds: nil, perSide: true),
            Move(id: "dead_bug", key: "sitUps", reps: 8, seconds: nil, perSide: true),
            Move(id: "superman", key: "sitUps", reps: 12, seconds: nil, perSide: false)
        ]
    ]

    static func makeSession(position: ProgramPosition, program: ProgramState, equipment: Equipment, minutes: Int, quick: Bool, split: WorkoutSplit = .fullBody, daysPerWeek: Int = 3) -> PlannedSession {
        func unique(_ moves: [Move]) -> [Move] {
            var seen = Set<String>()
            return moves.filter { seen.insert($0.id).inserted }
        }
        let allMoves = unique(plans.flatMap { $0 })
        let pushMoves = allMoves.filter { ["push_up", "incline_push_up", "pike_push_up"].contains($0.id) }
        let pullMoves = allMoves.filter { ["pull_up_negative", "ring_row", "scapular_pull_up", "superman"].contains($0.id) }
        let legMoves = allMoves.filter { ["air_squat", "reverse_lunge_bw", "split_squat", "single_leg_glute_bridge"].contains($0.id) }
        let coreMoves = allMoves.filter { ["plank", "dead_bug", "hollow_hold"].contains($0.id) }
        let selectedPlans: [[Move]]
        let names: [String]
        let focuses: [String]
        switch split {
        case .fullBody:
            selectedPlans = plans
            names = ["Full Body A", "Full Body B", "Full Body C"]
            focuses = ["Push, pull, legs & core", "Shoulders, legs & core", "Technique & full-body volume"]
        case .upperLower:
            selectedPlans = daysPerWeek <= 2
                ? [unique(pushMoves + pullMoves), unique(legMoves + coreMoves)]
                : [unique(pushMoves + pullMoves), unique(legMoves + coreMoves),
                   unique(pushMoves + pullMoves), unique(legMoves + coreMoves)]
            names = daysPerWeek <= 2 ? ["Upper Body", "Lower Body"] : ["Upper Body", "Lower Body", "Upper Body B", "Lower Body B"]
            focuses = ["Chest, shoulders, back & arms", "Quads, hamstrings, glutes & core",
                       "Upper-body strength", "Lower-body strength"]
        case .pushPullLegs:
            if daysPerWeek <= 2 {
                selectedPlans = [unique(pushMoves + legMoves), unique(pullMoves + coreMoves + legMoves)]
                names = ["Push + Legs", "Pull + Legs"]
                focuses = ["Chest, shoulders, triceps & legs", "Back, biceps, core & legs"]
            } else {
                selectedPlans = [pushMoves, pullMoves, unique(legMoves + coreMoves)]
                names = ["Push Day", "Pull Day", "Leg Day"]
                focuses = ["Chest, shoulders & triceps", "Back, rear shoulders & biceps", "Quads, hamstrings, glutes & core"]
            }
        case .muscleGroups:
            if daysPerWeek <= 2 {
                selectedPlans = [unique(pushMoves + pullMoves), unique(legMoves + coreMoves)]
                names = ["Upper Body", "Lower Body"]
                focuses = ["Chest, shoulders, back & arms", "Quads, hamstrings, glutes & core"]
            } else {
                selectedPlans = [pushMoves, pullMoves, legMoves, coreMoves, unique(pushMoves + pullMoves)]
                names = ["Chest & Triceps", "Back & Biceps", "Legs", "Core & Stability", "Upper Body"]
                focuses = ["Pushing muscles", "Pulling muscles", "Lower-body muscles", "Core strength", "Upper-body volume"]
            }
        }
        let day = position.sessionInWeek % selectedPlans.count
        var moves = selectedPlans[day]
        if !equipment.pullUpBar {
            moves = moves.map { ["pull_up_negative", "scapular_pull_up"].contains($0.id)
                ? Move(id: "superman", key: $0.key, reps: 10, seconds: nil, perSide: false) : $0 }
        }
        if !equipment.rings {
            moves = moves.map { $0.id == "ring_row"
                ? Move(id: equipment.pullUpBar ? "pull_up" : "superman", key: $0.key, reps: equipment.pullUpBar ? 3 : 10, seconds: nil, perSide: false) : $0 }
        }
        if (program.workingMax["pushUps"] ?? 0) < 10 {
            moves = moves.map { $0.id == "push_up" ? Move(id: "incline_push_up", key: $0.key, reps: 8, seconds: nil, perSide: false) : $0 }
        }
        moves = unique(moves)\n        var exercises: [PlannedExercise] = []
        for (index, move) in moves.enumerated() {
            let level = max(1, Int(program.workingMax[move.key] ?? 0))
            let rawTarget: Int
            switch move.key {
            case "pushUps": rawTarget = max(move.reps, min(20, level / 3 + move.reps / 2))
            case "pullUps": rawTarget = max(move.reps, min(12, level / 2 + move.reps / 2))
            case "squats": rawTarget = max(move.reps, min(24, level / 3 + move.reps / 2))
            default: rawTarget = move.reps
            }
            let target = max(1, Int((Double(rawTarget) * (position.week == 4 ? 0.7 : (program.lightenNext ? 0.85 : 1.0))).rounded()))
            let count = quick ? 2 : (position.week == 4 ? 2 : 3)
            let info = ExerciseCatalog.info(move.id)
            let sets = (0..<count).map { setIndex in
                PlannedSet(id: "c\(position.cycle)-w\(position.week)-s\(position.sessionInWeek)-e\(index)-s\(setIndex)",
                           reps: move.seconds == nil ? target : 0, seconds: move.seconds,
                           weightKg: nil, isAmrap: false, perSide: move.perSide, note: nil)
            }
            exercises.append(PlannedExercise(id: "ce\(index)", exerciseId: move.id, name: info.name,
                                             cues: info.cues, warmups: [], sets: sets,
                                             progressKey: "bw:\(move.key)", isBarbell: false, note: nil))
        }
        let selected = quick ? Array(exercises.prefix(3)) : exercises
        let blocks = selected.enumerated().map { index, exercise in
            WorkoutBlock(id: "cb\(index)", kind: .straight, title: "Exercise \(index + 1)",
                         note: nil, exercises: [exercise], restSeconds: 60,
                         estimatedSeconds: max(40, exercise.sets.reduce(0) { $0 + (($1.seconds ?? $1.reps * 3) + 10) } + 120))
        }
        let seconds = blocks.reduce(90) { $0 + $1.estimatedSeconds }
        return PlannedSession(id: "cal-c\(position.cycle)-w\(position.week)-s\(position.sessionInWeek)",
                              name: names[day], focus: focuses[day], cycle: position.cycle, week: position.week,
                              sessionInWeek: position.sessionInWeek, isDeload: position.week == 4,
                              isLightened: program.lightenNext, isQuick: quick,
                              warmup: ["2 min easy marching or jumping jacks", "Arm circles, hip circles and 10 easy squats"],
                              blocks: blocks, skippedBlocks: quick ? exercises.dropFirst(3).map(\.name) : [],
                              estimatedMinutes: min(minutes, max(12, Int((Double(seconds) / 60).rounded(.up)))))
    }

    @discardableResult
    static func apply(log: SessionLog, to program: inout ProgramState, sessionsPerWeek: Int) -> [String] {
        let byExercise = Dictionary(grouping: log.results, by: \.exerciseId)
        var outcomes: [String: Bool] = [:]
        for exercise in log.session.allExercises {
            guard let key = exercise.progressKey, key.hasPrefix("bw:") else { continue }
            let raw = String(key.dropFirst(3))
            let allComplete = exercise.sets.allSatisfy { set in
                guard let result = byExercise[exercise.id]?.first(where: { $0.setId == set.id }) else { return false }
                return result.completed && result.reps >= (set.seconds ?? set.reps)
            }
            outcomes[raw] = (outcomes[raw] ?? true) && allComplete
        }
        for (key, succeeded) in outcomes where succeeded {
            let current = program.workingMax[key] ?? 0
            program.workingMax[key] = current + 1
        }
        program.recentFeedback.append(log.feedback)
        if program.recentFeedback.count > 4 { program.recentFeedback.removeFirst(program.recentFeedback.count - 4) }
        if program.recentFeedback.suffix(2).count == 2 && program.recentFeedback.suffix(2).allSatisfy({ $0 == .tooMuch }) {
            program.lightenNext = true
        } else if log.session.isLightened {
            program.lightenNext = false
        }
        let finished = ProgramPosition(cycle: log.session.cycle, week: log.session.week, sessionInWeek: log.session.sessionInWeek)
        if SessionQueue.finish(finished, in: &program, sessionsPerWeek: sessionsPerWeek) {
            program.totalCompleted += 1
        }
        return ["Bodyweight progression updated from your completed sets."]
    }
}
