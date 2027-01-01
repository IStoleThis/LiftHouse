import Foundation

/// Everything the program generator needs besides the program state itself.
struct ProgramContext {
    var equipment: Equipment
    var goal: Goal
    var units: UnitSystem
    var sessionMinutes: Int
    var daysPerWeek: Int
    var workoutSplit: WorkoutSplit = .fullBody
}

enum MainScheme: Equatable {
    /// The week's heavy work: 3 sets on a 4-week wave, last set for max reps.
    case wave
    /// Extra practice at a lighter weight: 3 × 5.
    case volume
}

enum SlotKind: Equatable {
    case verticalPull(chin: Bool)
    case horizontalPush
    case horizontalPull
    case dip
    case core(alt: Bool)
    case hinge
    case singleLeg
    case squatPattern
    case shoulders(facePull: Bool)
    case biceps
    case triceps
    case rdl
    case barbellRow
}

enum BlockTemplate: Equatable {
    case main(Lift, MainScheme)
    case superset(SlotKind, SlotKind)
    case straight(SlotKind)
    case finisher
}

struct SessionTemplate {
    let name: String
    let focus: String
    let blocks: [BlockTemplate]
}

private struct RepRange {
    let low: Int
    let high: Int
    let step: Int
}

private struct WaveSet {
    let pct: Double
    let reps: Int
    let amrap: Bool
}

enum ProgramEngine {
    static let generalWarmup = [
        "2 min: jumping jacks or light kettlebell swings",
        "1 min: arm circles, hip circles and 10 air squats"
    ]

    // MARK: - Templates

    static func templates(daysPerWeek: Int, split: WorkoutSplit = .fullBody) -> [SessionTemplate] {
        let fullA2 = SessionTemplate(name: "Full Body A", focus: "Squat & Bench", blocks: [
            .main(.squat, .wave), .main(.bench, .wave),
            .superset(.verticalPull(chin: false), .core(alt: false)),
            .superset(.hinge, .shoulders(facePull: false))
        ])
        let fullB2 = SessionTemplate(name: "Full Body B", focus: "Deadlift & Press", blocks: [
            .main(.deadlift, .wave), .main(.overheadPress, .wave),
            .superset(.horizontalPush, .horizontalPull),
            .superset(.singleLeg, .biceps)
        ])
        let fullA = SessionTemplate(name: "Full Body A", focus: "Squat & Bench", blocks: [
            .main(.squat, .wave), .main(.bench, .wave),
            .superset(.verticalPull(chin: false), .core(alt: false)),
            .finisher
        ])
        let fullB = SessionTemplate(name: "Full Body B", focus: "Deadlift & Press", blocks: [
            .main(.deadlift, .wave), .main(.overheadPress, .wave),
            .superset(.horizontalPush, .horizontalPull),
            .superset(.shoulders(facePull: false), .biceps)
        ])
        let fullC = SessionTemplate(name: "Full Body C", focus: "Volume & accessories", blocks: [
            .main(.squat, .volume), .main(.bench, .volume),
            .superset(.verticalPull(chin: true), .singleLeg),
            .superset(.hinge, .core(alt: true))
        ])
        let upperA = SessionTemplate(name: "Upper A", focus: "Bench focus", blocks: [
            .main(.bench, .wave), .main(.overheadPress, .volume),
            .superset(.verticalPull(chin: false), .horizontalPush),
            .superset(.shoulders(facePull: false), .triceps)
        ])
        let lowerA = SessionTemplate(name: "Lower A", focus: "Squat focus", blocks: [
            .main(.squat, .wave), .straight(.rdl),
            .superset(.singleLeg, .core(alt: false)),
            .finisher
        ])
        let upperB = SessionTemplate(name: "Upper B", focus: "Press focus", blocks: [
            .main(.overheadPress, .wave), .main(.bench, .volume),
            .superset(.horizontalPull, .dip),
            .superset(.biceps, .shoulders(facePull: true))
        ])
        let lowerB = SessionTemplate(name: "Lower B", focus: "Deadlift focus", blocks: [
            .main(.deadlift, .wave), .main(.squat, .volume),
            .superset(.hinge, .core(alt: true)),
            .finisher
        ])
        let extra = SessionTemplate(name: "Day 5", focus: "Arms, core & conditioning", blocks: [
            .superset(.verticalPull(chin: true), .horizontalPush),
            .superset(.biceps, .triceps),
            .straight(.barbellRow),
            .superset(.hinge, .core(alt: false)),
            .finisher
        ])
        let push = SessionTemplate(name: "Push", focus: "Chest, shoulders & triceps", blocks: [
            .main(.bench, .wave), .main(.overheadPress, .volume),
            .superset(.horizontalPush, .dip), .straight(.triceps)
        ])
        let pull = SessionTemplate(name: "Pull", focus: "Back, rear shoulders & biceps", blocks: [
            .main(.row, .wave), .superset(.verticalPull(chin: false), .horizontalPull),
            .superset(.shoulders(facePull: true), .biceps)
        ])
        let legs = SessionTemplate(name: "Legs", focus: "Quads, hamstrings, glutes & core", blocks: [
            .main(.squat, .wave), .main(.deadlift, .volume),
            .superset(.singleLeg, .core(alt: false)), .straight(.hinge)
        ])
        let chest = SessionTemplate(name: "Chest", focus: "Chest & triceps", blocks: [
            .main(.bench, .wave), .superset(.horizontalPush, .dip), .straight(.triceps)
        ])
        let back = SessionTemplate(name: "Back", focus: "Back & biceps", blocks: [
            .main(.row, .wave), .superset(.verticalPull(chin: false), .horizontalPull), .straight(.biceps)
        ])
        let legsOnly = SessionTemplate(name: "Legs", focus: "Quads, hamstrings & glutes", blocks: [
            .main(.squat, .wave), .main(.deadlift, .volume), .superset(.singleLeg, .hinge)
        ])
        let shoulders = SessionTemplate(name: "Shoulders", focus: "Shoulders & upper-back stability", blocks: [
            .main(.overheadPress, .wave), .superset(.shoulders(facePull: true), .horizontalPull)
        ])
        let arms = SessionTemplate(name: "Arms & core", focus: "Biceps, triceps & core", blocks: [
            .superset(.biceps, .triceps), .superset(.core(alt: false), .core(alt: true))
        ])

        let pushAndLegs = SessionTemplate(name: "Push + Legs", focus: "Chest, shoulders, triceps & legs", blocks: push.blocks + legs.blocks)
        let pullAndLegs = SessionTemplate(name: "Pull + Legs", focus: "Back, biceps & legs", blocks: pull.blocks + legs.blocks)
        switch split {
        case .fullBody:
            switch daysPerWeek {
            case ..<3: return [fullA2, fullB2]
            case 3: return [fullA, fullB, fullC]
            case 4: return [upperA, lowerA, upperB, lowerB]
            default: return [upperA, lowerA, extra, upperB, lowerB]
            }
        case .upperLower:
            return daysPerWeek <= 2 ? [upperA, lowerA] :
                (daysPerWeek == 3 ? [upperA, lowerA, upperB] : [upperA, lowerA, upperB, lowerB, extra])
        case .pushPullLegs:
            return daysPerWeek <= 2 ? [pushAndLegs, pullAndLegs] :
                (daysPerWeek == 3 ? [push, pull, legs] : [push, pull, legs, push, pull])
        case .muscleGroups:
            if daysPerWeek <= 2 { return [upperA, lowerA] }
            return [chest, back, legsOnly, shoulders, arms].prefix(daysPerWeek).map { $0 }
        }
    }

    // MARK: - Program state

    static func startProgram(strength: StrengthProfile, bodyWeightKg: Double, equipment: Equipment) -> ProgramState {
        var state = ProgramState()
        refreshMaxes(&state, strength: strength, bodyWeightKg: bodyWeightKg, equipment: equipment)
        return state
    }

    /// Resets training maxes to 90% of the (new) 1RMs and working maxes to the tested reps.
    static func refreshMaxes(_ state: inout ProgramState, strength: StrengthProfile, bodyWeightKg: Double, equipment: Equipment) {
        for lift in Lift.allCases {
            let oneRepMax = strength.effectiveOneRepMax(lift, bodyWeightKg: bodyWeightKg)
            state.trainingMaxKg[lift.rawValue] = max(oneRepMax * 0.9, equipment.barKg)
        }
        for test in BodyweightTest.allCases {
            state.workingMax[test.rawValue] = Double(strength.reps(test))
        }
        state.accessories["romanian_deadlift"] = nil
        state.accessories["barbell_row"] = nil
    }

    static func position(of state: ProgramState) -> ProgramPosition {
        ProgramPosition(cycle: state.cycle, week: state.week, sessionInWeek: state.sessionInWeek)
    }

    static func advance(_ position: ProgramPosition, sessionsPerWeek: Int) -> ProgramPosition {
        var next = position
        next.sessionInWeek += 1
        if next.sessionInWeek >= max(1, sessionsPerWeek) {
            next.sessionInWeek = 0
            next.week += 1
            if next.week > 4 {
                next.week = 1
                next.cycle += 1
            }
        }
        return next
    }

    /// The workout `offset` places from now, counting any you've switched around.
    static func position(of state: ProgramState, offset: Int, sessionsPerWeek: Int) -> ProgramPosition {
        SessionQueue.upcoming(state, count: max(0, offset) + 1, sessionsPerWeek: sessionsPerWeek).last ?? position(of: state)
    }

    static func weekLabel(_ week: Int) -> String {
        switch week {
        case 1: return "Week 1 of 4 · Build (sets of 5)"
        case 2: return "Week 2 of 4 · Build (sets of 3)"
        case 3: return "Week 3 of 4 · Peak (5-3-1)"
        default: return "Week 4 of 4 · Deload (easy on purpose)"
        }
    }

    static func sessionTitle(position: ProgramPosition, daysPerWeek: Int) -> (name: String, focus: String) {
        let list = templates(daysPerWeek: daysPerWeek)
        let template = list[min(position.sessionInWeek, list.count - 1)]
        return (template.name, template.focus)
    }

    // MARK: - Session generation

    static func makeSession(position: ProgramPosition, program: ProgramState, context: ProgramContext, quick: Bool) -> PlannedSession {
        let list = templates(daysPerWeek: context.daysPerWeek, split: context.workoutSplit)
        let template = list[min(max(position.sessionInWeek, 0), list.count - 1)]
        let isDeload = position.week >= 4
        let lighten = program.lightenNext

        var candidates: [WorkoutBlock] = []
        for raw in template.blocks {
            let resolved = substitute(raw, equipment: context.equipment)
            if case .finisher = resolved, lighten || isDeload { continue }
            let blockId = "b\(candidates.count + 1)"
            if let block = buildBlock(resolved, id: blockId, week: position.week, program: program,
                                      context: context, lighten: lighten, isDeload: isDeload) {
                candidates.append(block)
            }
        }

        let (blocks, skipped, seconds) = fit(candidates, minutes: quick ? 15 : context.sessionMinutes, quick: quick)
        return PlannedSession(
            id: "c\(position.cycle)-w\(position.week)-s\(position.sessionInWeek)",
            name: template.name,
            focus: template.focus,
            cycle: position.cycle,
            week: position.week,
            sessionInWeek: position.sessionInWeek,
            isDeload: isDeload,
            isLightened: lighten,
            isQuick: quick,
            warmup: quick ? [generalWarmup[1]] : generalWarmup,
            blocks: blocks,
            skippedBlocks: skipped,
            estimatedMinutes: Int((Double(seconds) / 60).rounded(.up))
        )
    }

    static func substitute(_ block: BlockTemplate, equipment: Equipment) -> BlockTemplate {
        switch block {
        case .main(let lift, _):
            if !equipment.barbell {
                switch lift {
                case .squat: return .superset(.squatPattern, .singleLeg)
                case .bench: return .superset(.horizontalPush, .dip)
                case .deadlift: return .superset(.hinge, .singleLeg)
                case .overheadPress: return .superset(.horizontalPush, .shoulders(facePull: false))
                case .row: return .straight(.horizontalPull)
                }
            }
            if lift == .squat && !equipment.rack {
                return .superset(.squatPattern, .singleLeg)
            }
            return block
        case .straight(.rdl):
            return equipment.barbell ? block : .straight(.hinge)
        case .straight(.barbellRow):
            return equipment.barbell ? block : .straight(.horizontalPull)
        default:
            return block
        }
    }

    private static func buildBlock(_ template: BlockTemplate, id: String, week: Int, program: ProgramState,
                                   context: ProgramContext, lighten: Bool, isDeload: Bool) -> WorkoutBlock? {
        var rounds = isDeload ? 2 : 3
        if lighten { rounds = max(2, rounds - 1) }

        switch template {
        case .main(let lift, let scheme):
            let exercise = mainExercise(lift: lift, scheme: scheme, id: "\(id)-e0", week: week, program: program,
                                        context: context, lighten: lighten)
            let rest = isDeload ? 75 : (scheme == .wave ? 150 : 90)
            var note: String?
            if exercise.sets.contains(where: { $0.isAmrap }) {
                note = "Last set: as many clean reps as you can, stopping 1-2 reps before failure."
            } else if isDeload {
                note = "Deload week: light and crisp. Leave the gym feeling fresh."
            }
            var block = WorkoutBlock(id: id, kind: .main, title: scheme == .wave ? "Main lift" : "Volume work",
                                     note: note, exercises: [exercise], restSeconds: rest, estimatedSeconds: 0)
            block.estimatedSeconds = estimate(block)
            return block

        case .superset(let first, let second):
            let a = resolve(first, rounds: rounds, id: "\(id)-e0", program: program, context: context)
            let b = resolve(second, rounds: rounds, id: "\(id)-e1", program: program, context: context)
            let exercises = [a, b].compactMap { $0 }
            if exercises.isEmpty { return nil }
            let isPair = exercises.count == 2
            var block = WorkoutBlock(id: id, kind: isPair ? .superset : .straight,
                                     title: isPair ? "Superset" : "Accessory",
                                     note: isPair ? "Alternate A and B. Rest after each pair." : nil,
                                     exercises: exercises, restSeconds: isPair ? 75 : 60, estimatedSeconds: 0)
            block.estimatedSeconds = estimate(block)
            return block

        case .straight(let slot):
            guard let exercise = resolve(slot, rounds: rounds, id: "\(id)-e0", program: program, context: context) else { return nil }
            var block = WorkoutBlock(id: id, kind: .straight, title: "Accessory", note: nil,
                                     exercises: [exercise], restSeconds: exercise.isBarbell ? 90 : 60, estimatedSeconds: 0)
            block.estimatedSeconds = estimate(block)
            return block

        case .finisher:
            return finisher(id: id, program: program, context: context)
        }
    }

    // MARK: - Main lifts

    private static func waveSets(week: Int) -> [WaveSet] {
        switch week {
        case 1: return [WaveSet(pct: 0.65, reps: 5, amrap: false), WaveSet(pct: 0.75, reps: 5, amrap: false), WaveSet(pct: 0.85, reps: 5, amrap: true)]
        case 2: return [WaveSet(pct: 0.70, reps: 3, amrap: false), WaveSet(pct: 0.80, reps: 3, amrap: false), WaveSet(pct: 0.90, reps: 3, amrap: true)]
        case 3: return [WaveSet(pct: 0.75, reps: 5, amrap: false), WaveSet(pct: 0.85, reps: 3, amrap: false), WaveSet(pct: 0.95, reps: 1, amrap: true)]
        default: return [WaveSet(pct: 0.40, reps: 5, amrap: false), WaveSet(pct: 0.50, reps: 5, amrap: false), WaveSet(pct: 0.60, reps: 5, amrap: false)]
        }
    }

    private static func volumePercent(week: Int) -> Double {
        switch week {
        case 1: return 0.65
        case 2: return 0.70
        case 3: return 0.75
        default: return 0.50
        }
    }

    private static func mainExercise(lift: Lift, scheme: MainScheme, id: String, week: Int, program: ProgramState,
                                     context: ProgramContext, lighten: Bool) -> PlannedExercise {
        let equipment = context.equipment
        var exerciseId: String
        var scale = 1.0
        switch lift {
        case .squat: exerciseId = "back_squat"
        case .bench:
            if equipment.rack && equipment.bench {
                exerciseId = "bench_press"
            } else {
                exerciseId = "floor_press"
                scale = 0.9
            }
        case .deadlift: exerciseId = "deadlift"
        case .overheadPress: exerciseId = "overhead_press"
        case .row: exerciseId = "barbell_row"
        }
        let trainingMax = max(program.trainingMax(lift), equipment.barKg) * scale * (lighten ? 0.9 : 1.0)
        func load(_ pct: Double) -> Double {
            Units.roundBarbell(trainingMax * pct, barKg: equipment.barKg, system: context.units)
        }

        var sets: [PlannedSet] = []
        var warmups: [PlannedSet] = []
        let isDeload = week >= 4
        switch scheme {
        case .wave:
            let plan = waveSets(week: week)
            for (index, item) in plan.enumerated() {
                sets.append(PlannedSet(id: "\(id)-s\(index)", reps: item.reps, seconds: nil, weightKg: load(item.pct),
                                       isAmrap: item.amrap && !lighten, perSide: false, note: "\(Int((item.pct * 100).rounded()))%"))
            }
            if context.goal == .bulk && !isDeload && !lighten {
                let backOff = load(plan[0].pct)
                for index in 0..<2 {
                    sets.append(PlannedSet(id: "\(id)-b\(index)", reps: 5, seconds: nil, weightKg: backOff,
                                           isAmrap: false, perSide: false, note: "Back-off"))
                }
            }
            warmups = warmupSets(id: id, firstWorkingKg: sets.first?.weightKg ?? equipment.barKg, trainingMax: trainingMax,
                                 context: context, isDeload: isDeload)
        case .volume:
            let pct = volumePercent(week: week)
            let count = isDeload ? 2 : 3
            for index in 0..<count {
                sets.append(PlannedSet(id: "\(id)-s\(index)", reps: 5, seconds: nil, weightKg: load(pct),
                                       isAmrap: false, perSide: false, note: "\(Int((pct * 100).rounded()))%"))
            }
            let first = sets.first?.weightKg ?? equipment.barKg
            let half = load(0.5)
            if half > equipment.barKg + 0.1 && half < first - 0.1 {
                warmups = [
                    PlannedSet(id: "\(id)-w0", reps: 8, seconds: nil, weightKg: equipment.barKg, isAmrap: false, perSide: false, note: "Warm-up"),
                    PlannedSet(id: "\(id)-w1", reps: 5, seconds: nil, weightKg: half, isAmrap: false, perSide: false, note: "Warm-up")
                ]
            } else if first > equipment.barKg + 0.1 {
                warmups = [PlannedSet(id: "\(id)-w0", reps: 8, seconds: nil, weightKg: equipment.barKg, isAmrap: false, perSide: false, note: "Warm-up")]
            }
        }

        let info = ExerciseCatalog.info(exerciseId)
        var note: String?
        if exerciseId == "floor_press" {
            note = "No rack or bench set up, so bench days use the floor press."
        }
        return PlannedExercise(id: id, exerciseId: exerciseId, name: info.name, cues: info.cues, warmups: warmups,
                               sets: sets, progressKey: "main:\(lift.rawValue)", isBarbell: true, note: note)
    }

    private static func warmupSets(id: String, firstWorkingKg: Double, trainingMax: Double,
                                   context: ProgramContext, isDeload: Bool) -> [PlannedSet] {
        let bar = context.equipment.barKg
        guard firstWorkingKg > bar + 0.1 else { return [] }
        var weights: [Double] = [bar]
        if !isDeload {
            for pct in [0.4, 0.5, 0.6] {
                let weight = Units.roundBarbell(trainingMax * pct, barKg: bar, system: context.units)
                if let last = weights.last, weight > last + 0.1, weight < firstWorkingKg - 0.1 {
                    weights.append(weight)
                }
            }
        }
        let repsFor: [Int] = [10, 5, 5, 3]
        return weights.enumerated().map { index, weight in
            PlannedSet(id: "\(id)-w\(index)", reps: repsFor[min(index, repsFor.count - 1)], seconds: nil,
                       weightKg: weight, isAmrap: false, perSide: false, note: "Warm-up")
        }
    }

    // MARK: - Accessories

    private static let ranges: [String: RepRange] = [
        "kb_swing": RepRange(low: 12, high: 25, step: 2),
        "goblet_squat": RepRange(low: 10, high: 20, step: 1),
        "kb_row": RepRange(low: 8, high: 15, step: 1),
        "db_lateral_raise": RepRange(low: 12, high: 20, step: 1),
        "db_curl": RepRange(low: 10, high: 20, step: 1),
        "db_overhead_extension": RepRange(low: 10, high: 20, step: 1),
        "split_squat": RepRange(low: 8, high: 15, step: 1),
        "reverse_lunge": RepRange(low: 10, high: 16, step: 1),
        "ring_face_pull": RepRange(low: 12, high: 20, step: 1),
        "glute_bridge": RepRange(low: 12, high: 25, step: 2),
        "romanian_deadlift": RepRange(low: 8, high: 10, step: 1),
        "barbell_row": RepRange(low: 8, high: 10, step: 1)
    ]

    private static func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        min(max(value, low), high)
    }

    private static func sets(_ count: Int, reps: Int, prefix: String, weightKg: Double? = nil,
                             perSide: Bool = false, seconds: Int? = nil, note: String? = nil) -> [PlannedSet] {
        (0..<max(1, count)).map { index in
            PlannedSet(id: "\(prefix)-s\(index)", reps: reps, seconds: seconds, weightKg: weightKg,
                       isAmrap: false, perSide: perSide, note: note)
        }
    }

    private static func make(_ exerciseId: String, id: String, sets: [PlannedSet], key: String?,
                             barbell: Bool = false, note: String? = nil) -> PlannedExercise {
        let info = ExerciseCatalog.info(exerciseId)
        return PlannedExercise(id: id, exerciseId: exerciseId, name: info.name, cues: info.cues, warmups: [],
                               sets: sets, progressKey: key, isBarbell: barbell, note: note)
    }

    /// Fixed-weight or bodyweight accessory that progresses by adding reps.
    private static func accessory(_ exerciseId: String, rounds: Int, id: String, program: ProgramState,
                                  weightKg: Double? = nil) -> PlannedExercise {
        let range = ranges[exerciseId] ?? RepRange(low: 10, high: 15, step: 1)
        let reps = clamp(program.accessories[exerciseId]?.reps ?? range.low, range.low, range.high)
        let perSide = ExerciseCatalog.info(exerciseId).perSide
        var note: String?
        if reps >= range.high { note = "Top of the rep range: slow the lowering to 3 seconds to keep progressing." }
        return make(exerciseId, id: id, sets: sets(rounds, reps: reps, prefix: id, weightKg: weightKg, perSide: perSide),
                    key: "acc:\(exerciseId)", note: note)
    }

    /// Barbell accessory with double progression (add reps, then weight).
    private static func barbellAccessory(_ exerciseId: String, startKg: Double, rounds: Int, id: String,
                                         program: ProgramState, context: ProgramContext) -> PlannedExercise {
        let range = ranges[exerciseId] ?? RepRange(low: 8, high: 10, step: 1)
        let state = program.accessories[exerciseId]
        let weight = Units.roundBarbell(state?.weightKg ?? startKg, barKg: context.equipment.barKg, system: context.units)
        let reps = clamp(state?.reps ?? range.low, range.low, range.high)
        return make(exerciseId, id: id, sets: sets(rounds, reps: reps, prefix: id, weightKg: weight),
                    key: "bar:\(exerciseId)", barbell: true)
    }

    private static func resolve(_ slot: SlotKind, rounds: Int, id: String, program: ProgramState,
                                context: ProgramContext) -> PlannedExercise? {
        let eq = context.equipment
        switch slot {
        case .verticalPull(let chin):
            let working = program.working(.pullUps)
            if !eq.pullUpBar {
                return eq.rings ? resolve(.horizontalPull, rounds: rounds, id: id, program: program, context: context) : nil
            }
            if working < 1 {
                return make("pull_up_negative", id: id, sets: sets(rounds, reps: 3, prefix: id, note: "5-second lowering"),
                            key: "bw:pullUps")
            }
            if working < 5 {
                let reps = max(1, Int(working / 2))
                return make("pull_up_cluster", id: id, sets: sets(rounds + 2, reps: reps, prefix: id), key: "bw:pullUps")
            }
            if working >= 15 && eq.dumbbells {
                let reps = clamp(Int((working * 0.4).rounded()), 4, 8)
                return make("weighted_pull_up", id: id, sets: sets(rounds, reps: reps, prefix: id, weightKg: eq.dumbbellKg),
                            key: "bw:pullUps")
            }
            let reps = clamp(Int((working * 0.6).rounded()), 3, 12)
            return make(chin ? "chin_up" : "pull_up", id: id, sets: sets(rounds, reps: reps, prefix: id), key: "bw:pullUps")

        case .horizontalPush:
            let working = program.working(.pushUps)
            if working < 5 {
                return make("incline_push_up", id: id, sets: sets(rounds, reps: clamp(6 + Int(working * 1.5), 6, 15), prefix: id),
                            key: "bw:pushUps")
            }
            if working < 30 {
                return make("push_up", id: id, sets: sets(rounds, reps: clamp(Int((working * 0.6).rounded()), 3, 20), prefix: id),
                            key: "bw:pushUps")
            }
            if eq.rings {
                return make("ring_push_up", id: id, sets: sets(rounds, reps: clamp(Int((working * 0.35).rounded()), 6, 15), prefix: id),
                            key: "bw:pushUps")
            }
            if eq.bench {
                return make("feet_elevated_push_up", id: id,
                            sets: sets(rounds, reps: clamp(Int((working * 0.45).rounded()), 8, 20), prefix: id), key: "bw:pushUps")
            }
            return make("push_up", id: id, sets: sets(rounds, reps: clamp(Int((working * 0.6).rounded()), 3, 25), prefix: id),
                        key: "bw:pushUps")

        case .dip:
            let working = program.working(.pushUps)
            if working >= 25 && eq.rings {
                return make("ring_dip", id: id, sets: sets(rounds, reps: clamp(Int((working / 5).rounded()), 3, 12), prefix: id),
                            key: "bw:pushUps")
            }
            if eq.bench {
                return make("bench_dip", id: id, sets: sets(rounds, reps: clamp(Int((working * 0.4).rounded()) + 5, 6, 15), prefix: id),
                            key: "bw:pushUps")
            }
            return make("close_grip_push_up", id: id,
                        sets: sets(rounds, reps: clamp(Int((working * 0.5).rounded()), 3, 15), prefix: id), key: "bw:pushUps")

        case .horizontalPull:
            if eq.rings {
                let working = program.working(.pullUps)
                if working >= 10 && eq.bench {
                    return make("feet_elevated_ring_row", id: id,
                                sets: sets(rounds, reps: clamp(8 + Int(working / 3), 8, 15), prefix: id), key: "bw:pullUps")
                }
                return make("ring_row", id: id, sets: sets(rounds, reps: clamp(8 + Int(working), 8, 15), prefix: id),
                            key: "bw:pullUps")
            }
            if eq.kettlebell {
                return accessory("kb_row", rounds: rounds, id: id, program: program, weightKg: eq.kettlebellKg)
            }
            if eq.barbell {
                return resolve(.barbellRow, rounds: rounds, id: id, program: program, context: context)
            }
            return nil

        case .core(let alt):
            let working = program.working(.sitUps)
            if working < 15 {
                if alt {
                    return make("plank", id: id, sets: sets(rounds, reps: 0, prefix: id, seconds: clamp(20 + Int(working * 2), 20, 60)),
                                key: "bw:sitUps")
                }
                return make("dead_bug", id: id, sets: sets(rounds, reps: clamp(6 + Int(working / 3), 6, 12), prefix: id, perSide: true),
                            key: "bw:sitUps")
            }
            if working < 40 {
                if !alt && eq.pullUpBar {
                    return make("hanging_knee_raise", id: id,
                                sets: sets(rounds, reps: clamp(Int((working / 4).rounded()), 6, 15), prefix: id), key: "bw:sitUps")
                }
                if eq.kettlebell {
                    return make("weighted_situp", id: id,
                                sets: sets(rounds, reps: clamp(Int((working / 4).rounded()), 8, 15), prefix: id, weightKg: eq.kettlebellKg),
                                key: "bw:sitUps")
                }
                return make("plank", id: id, sets: sets(rounds, reps: 0, prefix: id, seconds: clamp(30 + Int(working), 30, 75)),
                            key: "bw:sitUps")
            }
            if alt && eq.rings {
                return make("ring_fallout", id: id, sets: sets(rounds, reps: clamp(Int((working / 6).rounded()), 6, 12), prefix: id),
                            key: "bw:sitUps")
            }
            if eq.pullUpBar {
                return make("hanging_leg_raise", id: id,
                            sets: sets(rounds, reps: clamp(Int((working / 6).rounded()), 6, 12), prefix: id), key: "bw:sitUps")
            }
            return make("plank", id: id, sets: sets(rounds, reps: 0, prefix: id, seconds: 60), key: "bw:sitUps")

        case .hinge:
            if eq.kettlebell {
                return accessory("kb_swing", rounds: rounds, id: id, program: program, weightKg: eq.kettlebellKg)
            }
            if eq.barbell {
                return resolve(.rdl, rounds: rounds, id: id, program: program, context: context)
            }
            return accessory("glute_bridge", rounds: rounds, id: id, program: program)

        case .singleLeg:
            if eq.bench {
                return accessory("split_squat", rounds: rounds, id: id, program: program,
                                 weightKg: eq.dumbbells ? eq.dumbbellKg : nil)
            }
            return accessory("reverse_lunge", rounds: rounds, id: id, program: program,
                             weightKg: eq.dumbbells ? eq.dumbbellKg : nil)

        case .squatPattern:
            if eq.kettlebell {
                return accessory("goblet_squat", rounds: rounds, id: id, program: program, weightKg: eq.kettlebellKg)
            }
            let working = program.working(.squats)
            return make("air_squat", id: id, sets: sets(rounds, reps: clamp(Int(working * 0.5), 10, 30), prefix: id),
                        key: "bw:squats")

        case .shoulders(let facePull):
            if facePull && eq.rings {
                return accessory("ring_face_pull", rounds: rounds, id: id, program: program)
            }
            if eq.dumbbells {
                return accessory("db_lateral_raise", rounds: rounds, id: id, program: program, weightKg: eq.dumbbellKg)
            }
            if eq.rings {
                return accessory("ring_face_pull", rounds: rounds, id: id, program: program)
            }
            return nil

        case .biceps:
            if eq.dumbbells {
                return accessory("db_curl", rounds: rounds, id: id, program: program, weightKg: eq.dumbbellKg)
            }
            return nil

        case .triceps:
            if eq.dumbbells {
                return accessory("db_overhead_extension", rounds: rounds, id: id, program: program, weightKg: eq.dumbbellKg)
            }
            return resolve(.dip, rounds: rounds, id: id, program: program, context: context)

        case .rdl:
            guard eq.barbell else { return nil }
            let start = max(program.trainingMax(.deadlift) * 0.55, eq.barKg)
            return barbellAccessory("romanian_deadlift", startKg: start, rounds: rounds, id: id, program: program, context: context)

        case .barbellRow:
            guard eq.barbell else { return nil }
            let start = max(program.trainingMax(.row) * 0.75, eq.barKg)
            return barbellAccessory("barbell_row", startKg: start, rounds: rounds, id: id, program: program, context: context)
        }
    }

    private static func finisher(id: String, program: ProgramState, context: ProgramContext) -> WorkoutBlock? {
        let eq = context.equipment
        var block: WorkoutBlock
        if context.goal == .bulk {
            guard eq.pullUpBar else { return nil }
            let hang = make("dead_hang", id: "\(id)-e0", sets: sets(3, reps: 0, prefix: "\(id)-e0", seconds: 30), key: nil)
            block = WorkoutBlock(id: id, kind: .finisher, title: "Finisher",
                                 note: "Low-fatigue finisher for grip and shoulders, so your calories go to growth.",
                                 exercises: [hang], restSeconds: 45, estimatedSeconds: 0)
        } else {
            let minutes = context.goal == .cut ? 8 : 6
            let rounds = minutes / 2
            let first: PlannedExercise
            if eq.kettlebell {
                first = make("kb_swing", id: "\(id)-e0", sets: sets(rounds, reps: 15, prefix: "\(id)-e0", weightKg: eq.kettlebellKg), key: nil)
            } else {
                first = make("burpee", id: "\(id)-e0", sets: sets(rounds, reps: 8, prefix: "\(id)-e0"), key: nil)
            }
            let squatReps = clamp(Int(program.working(.squats) * 0.3), 10, 25)
            let second = make("air_squat", id: "\(id)-e1", sets: sets(rounds, reps: squatReps, prefix: "\(id)-e1"), key: nil)
            block = WorkoutBlock(id: id, kind: .finisher, title: "Finisher · \(minutes)-min EMOM",
                                 note: "Every minute on the minute: odd minutes A, even minutes B. Rest whatever is left of each minute.",
                                 exercises: [first, second], restSeconds: 30, estimatedSeconds: 0)
        }
        block.estimatedSeconds = estimate(block)
        return block
    }

    // MARK: - Time

    static func setSeconds(_ set: PlannedSet) -> Int {
        if let seconds = set.seconds { return seconds + 10 }
        let reps = set.isAmrap ? set.reps + 3 : set.reps
        return max(25, reps * (set.perSide ? 2 : 1) * 3 + 10)
    }

    static func estimate(_ block: WorkoutBlock) -> Int {
        switch block.kind {
        case .main:
            guard let exercise = block.exercises.first else { return 0 }
            let warm = exercise.warmups.reduce(0) { $0 + setSeconds($1) + 30 }
            let work = exercise.sets.reduce(0) { $0 + setSeconds($1) }
            return 45 + warm + work + block.restSeconds * max(0, exercise.sets.count - 1)
        case .superset:
            let rounds = block.exercises.map { $0.sets.count }.max() ?? 0
            var perRound = 15
            for exercise in block.exercises { perRound += exercise.sets.first.map(setSeconds) ?? 0 }
            return 30 + rounds * perRound + max(0, rounds - 1) * block.restSeconds
        case .straight:
            guard let exercise = block.exercises.first else { return 0 }
            let work = exercise.sets.reduce(0) { $0 + setSeconds($1) }
            return 30 + work + block.restSeconds * max(0, exercise.sets.count - 1)
        case .finisher:
            if block.title.contains("EMOM") {
                let rounds = block.exercises.first?.sets.count ?? 0
                return 30 + rounds * 2 * 60
            }
            let work = block.exercises.flatMap { $0.sets }.reduce(0) { $0 + setSeconds($1) }
            let sets = block.exercises.first?.sets.count ?? 0
            return 30 + work + block.restSeconds * max(0, sets - 1)
        }
    }

    /// Drops an optional back-off set or a round so a block fits a tighter budget.
    private static func shrink(_ block: WorkoutBlock) -> WorkoutBlock? {
        var copy = block
        switch block.kind {
        case .main:
            guard var exercise = copy.exercises.first else { return nil }
            let backOff = exercise.sets.filter { $0.note == "Back-off" }
            if !backOff.isEmpty {
                exercise.sets.removeAll { $0.note == "Back-off" }
            } else if exercise.sets.count > 2 && !exercise.sets.contains(where: { $0.isAmrap }) {
                exercise.sets.removeLast()
            } else {
                return nil
            }
            copy.exercises[0] = exercise
        case .superset, .straight:
            let rounds = copy.exercises.map { $0.sets.count }.max() ?? 0
            guard rounds > 2 else { return nil }
            for index in copy.exercises.indices {
                if copy.exercises[index].sets.count > 2 {
                    copy.exercises[index].sets.removeLast()
                }
            }
        case .finisher:
            return nil
        }
        copy.estimatedSeconds = estimate(copy)
        return copy
    }

    private static func fit(_ blocks: [WorkoutBlock], minutes: Int, quick: Bool) -> ([WorkoutBlock], [String], Int) {
        let budget = Double(minutes * 60 + 45)
        var total = quick ? 60 : 180
        var kept: [WorkoutBlock] = []
        var skipped: [String] = []
        for (index, block) in blocks.enumerated() {
            if index == 0 {
                var first = block
                if quick && block.kind != .main {
                    while let smaller = shrink(first) { first = smaller }
                }
                kept.append(first)
                total += first.estimatedSeconds
                continue
            }
            if quick {
                // Quick version: main lift plus one accessory pair, trimmed to 2 rounds.
                if kept.count >= 2 || block.kind == .main || block.kind == .finisher {
                    skipped.append(blockName(block))
                    continue
                }
                var trimmed = block
                while let smaller = shrink(trimmed) { trimmed = smaller }
                kept.append(trimmed)
                total += trimmed.estimatedSeconds
                continue
            }
            if Double(total + block.estimatedSeconds) <= budget {
                kept.append(block)
                total += block.estimatedSeconds
            } else if let smaller = shrink(block), Double(total + smaller.estimatedSeconds) <= budget {
                kept.append(smaller)
                total += smaller.estimatedSeconds
            } else {
                skipped.append(blockName(block))
            }
        }
        return (kept, skipped, total)
    }

    private static func blockName(_ block: WorkoutBlock) -> String {
        block.exercises.map { $0.name }.joined(separator: " + ")
    }

    // MARK: - Summaries

    static func setSummary(_ exercise: PlannedExercise, units: UnitSystem) -> String {
        guard let first = exercise.sets.first else { return "" }
        var text: String
        if let seconds = first.seconds {
            text = "\(exercise.sets.count) × \(seconds) s"
        } else {
            let reps = exercise.sets.map { $0.isAmrap ? "\($0.reps)+" : "\($0.reps)" }
            if Set(reps).count == 1 {
                text = "\(exercise.sets.count) × \(reps[0])"
            } else {
                text = reps.joined(separator: " · ")
            }
        }
        if first.perSide { text += " per side" }
        let weights = exercise.sets.compactMap { $0.weightKg }
        if let low = weights.min(), let high = weights.max() {
            if abs(high - low) < 0.1 {
                text += " @ \(Units.formatWeight(low, units))"
            } else {
                let lowText = Units.formatNumber(Units.displayWeight(low, units), maxFractionDigits: 1)
                text += " @ \(lowText)–\(Units.formatWeight(high, units))"
            }
        }
        return text
    }

    // MARK: - Recovery days

    static func recoveryPlan(equipment: Equipment) -> [RecoveryItem] {
        var items = [
            RecoveryItem(name: "Easy walk", detail: "10-20 minutes at a pace where you can still talk"),
            RecoveryItem(name: "World's greatest stretch", detail: "5 slow reps per side"),
            RecoveryItem(name: "Hip flexor stretch", detail: "45 seconds per side")
        ]
        if equipment.pullUpBar {
            items.append(RecoveryItem(name: "Dead hang", detail: "2 × 20-30 seconds"))
        }
        items.append(RecoveryItem(name: "Cat-cow", detail: "10 slow reps"))
        return items
    }

    // MARK: - Progression

    private enum Outcome {
        case up
        case hold
        case down
    }

    private static func outcome(of exercise: PlannedExercise, results: [SetResult]) -> Outcome {
        var allHit = !exercise.sets.isEmpty
        var shortfalls: [Int] = []
        for set in exercise.sets {
            guard let result = results.first(where: { $0.setId == set.id }), result.completed else {
                allHit = false
                continue
            }
            let target = set.seconds ?? set.reps
            if result.reps < target {
                allHit = false
                shortfalls.append(target - result.reps)
            }
        }
        if allHit { return .up }
        if shortfalls.count >= 2 && shortfalls.reduce(0, +) / shortfalls.count >= 2 { return .down }
        return .hold
    }

    /// Applies a finished workout to the program: progression, feedback and position.
    /// Returns short messages to show the user.
    @discardableResult
    static func apply(log: SessionLog, to program: inout ProgramState, context: ProgramContext) -> [String] {
        var messages: [String] = []
        let session = log.session
        let byExercise = Dictionary(grouping: log.results, by: { $0.exerciseId })

        var bodyweight: [String: Outcome] = [:]
        for exercise in session.allExercises {
            let results = byExercise[exercise.id] ?? []
            guard let key = exercise.progressKey else { continue }
            let result = outcome(of: exercise, results: results)

            if key.hasPrefix("main:") {
                let lift = String(key.dropFirst(5))
                for set in exercise.sets where set.isAmrap {
                    if let logged = results.first(where: { $0.setId == set.id }), logged.completed {
                        program.amraps.append(AmrapEntry(lift: lift, cycle: session.cycle, week: session.week,
                                                         weightKg: logged.weightKg ?? set.weightKg ?? 0,
                                                         targetReps: set.reps, reps: logged.reps))
                    }
                }
            } else if key.hasPrefix("bw:") {
                guard !session.isDeload else { continue }
                switch (bodyweight[key], result) {
                case (.some(.down), _), (_, .down): bodyweight[key] = .down
                case (.some(.hold), _), (_, .hold): bodyweight[key] = .hold
                default: bodyweight[key] = .up
                }
            } else if key.hasPrefix("acc:") {
                let id = String(key.dropFirst(4))
                guard result == .up, let range = ranges[id] else { continue }
                let current = program.accessories[id]?.reps ?? exercise.sets.first?.reps ?? range.low
                program.accessories[id] = AccessoryProgress(reps: min(current + range.step, range.high), weightKg: nil)
            } else if key.hasPrefix("bar:") {
                let id = String(key.dropFirst(4))
                guard let range = ranges[id] else { continue }
                let weight = program.accessories[id]?.weightKg ?? exercise.sets.first?.weightKg ?? context.equipment.barKg
                let reps = program.accessories[id]?.reps ?? exercise.sets.first?.reps ?? range.low
                let increment = Units.kilograms(fromDisplay: id == "romanian_deadlift" ? (context.units == .imperial ? 10 : 5) : (context.units == .imperial ? 5 : 2.5), context.units)
                switch result {
                case .up:
                    if reps >= range.high {
                        program.accessories[id] = AccessoryProgress(reps: range.low, weightKg: weight + increment)
                    } else {
                        program.accessories[id] = AccessoryProgress(reps: reps + 1, weightKg: weight)
                    }
                case .down:
                    program.accessories[id] = AccessoryProgress(reps: range.low, weightKg: max(context.equipment.barKg, weight - increment))
                case .hold:
                    program.accessories[id] = AccessoryProgress(reps: reps, weightKg: weight)
                }
            }
        }

        for (key, result) in bodyweight {
            let raw = String(key.dropFirst(3))
            guard let test = BodyweightTest(rawValue: raw) else { continue }
            let current = program.working(test)
            switch result {
            case .up: program.workingMax[raw] = current + test.progressionStep
            case .down: program.workingMax[raw] = max(0, current - test.progressionStep)
            case .hold: break
            }
        }

        // Feedback-driven fatigue management.
        program.recentFeedback.append(log.feedback)
        if program.recentFeedback.count > 4 { program.recentFeedback.removeFirst(program.recentFeedback.count - 4) }
        if session.isLightened { program.lightenNext = false }
        let lastTwo = program.recentFeedback.suffix(2)
        if lastTwo.count == 2 && lastTwo.allSatisfy({ $0 == .tooMuch }) {
            program.lightenNext = true
            messages.append("Two tough sessions in a row, so the next workout is dialed back about 10% to let you recover.")
        } else if log.feedback == .tooMuch {
            messages.append("Noted. If the next one feels like that too, the plan lightens up automatically.")
        }

        // Move on only when this workout was still waiting to be done.
        let finished = ProgramPosition(cycle: session.cycle, week: session.week, sessionInWeek: session.sessionInWeek)
        let before = SessionQueue.earliest(program, sessionsPerWeek: context.daysPerWeek)
        if SessionQueue.finish(finished, in: &program, sessionsPerWeek: context.daysPerWeek) {
            program.totalCompleted += 1
            let next = SessionQueue.earliest(program, sessionsPerWeek: context.daysPerWeek)
            if next.cycle > before.cycle {
                messages.append(contentsOf: completeCycle(&program, cycle: before.cycle, context: context))
            } else if next.week != before.week {
                if next.week == 4 {
                    messages.append("Week 3 done. Next week is a deload: same days, much lighter. It's how you keep progressing without burning out.")
                } else {
                    messages.append("Week \(before.week) done. On to \(weekLabel(next.week).lowercased()).")
                }
            }
        }
        return messages
    }

    private static func completeCycle(_ program: inout ProgramState, cycle: Int, context: ProgramContext) -> [String] {
        var changes: [String] = []
        var resets: [String] = []
        for lift in Lift.allCases {
            let entries = program.amraps.filter { $0.lift == lift.rawValue && $0.cycle == cycle }
            let old = program.trainingMax(lift)
            let increment = lift.increment(context.units)
            var updated = old + increment
            if entries.contains(where: { $0.reps < $0.targetReps }) {
                updated = max(old * 0.9, context.equipment.barKg)
                resets.append(lift.shortName)
            } else if let best = entries.map({ StrengthProfile.estimateOneRepMax(weight: $0.weightKg, reps: $0.reps) }).max(),
                      best * 0.9 > old + 2 * increment {
                updated = old + 2 * increment
            }
            program.trainingMaxKg[lift.rawValue] = updated
            if lift != .row {
                let before = Units.formatNumber(Units.roundDisplay(old, system: context.units), maxFractionDigits: 1)
                changes.append("\(lift.shortName) \(before) → \(Units.formatWeight(Units.kilograms(fromDisplay: Units.roundDisplay(updated, system: context.units), context.units), context.units))")
            }
        }
        program.amraps.removeAll { $0.cycle < cycle }
        var messages = ["Cycle \(cycle) complete! New training maxes: " + changes.joined(separator: ", ") + "."]
        if !resets.isEmpty {
            messages.append("\(resets.joined(separator: " and ")) missed reps on a top set, so \(resets.count == 1 ? "its" : "their") training max dropped 10% to rebuild momentum.")
        }
        return messages
    }
}
