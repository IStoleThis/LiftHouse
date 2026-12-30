import Foundation

/// The program's upcoming workouts as a line you can rearrange.
///
/// Workouts trade places, so none is ever skipped: each one keeps the weights of the program week
/// it came from, and a week only ends once all of its workouts are done.
enum SessionQueue {
    /// The next `count` workouts in the order you'll do them.
    static func upcoming(_ program: ProgramState, count: Int, sessionsPerWeek: Int) -> [ProgramPosition] {
        var (line, resume) = load(program, sessionsPerWeek)
        while line.count < count {
            line.append(resume)
            resume = ProgramEngine.advance(resume, sessionsPerWeek: sessionsPerWeek)
        }
        return Array(line.prefix(max(0, count)))
    }

    /// The first workout of the program you haven't done, whatever order you're doing them in.
    static func earliest(_ program: ProgramState, sessionsPerWeek: Int) -> ProgramPosition {
        let (line, resume) = load(program, sessionsPerWeek)
        return min(line.min() ?? resume, resume)
    }

    /// Trades two workouts (0 = the next one).
    static func swap(_ first: Int, _ second: Int, in program: inout ProgramState, sessionsPerWeek: Int) {
        guard first != second, first >= 0, second >= 0 else { return }
        rearrange(&program, through: max(first, second), sessionsPerWeek: sessionsPerWeek) { $0.swapAt(first, second) }
    }

    /// Moves a workout to another place in line. The ones in between close up.
    static func move(_ from: Int, to: Int, in program: inout ProgramState, sessionsPerWeek: Int) {
        guard from != to, from >= 0, to >= 0 else { return }
        rearrange(&program, through: max(from, to), sessionsPerWeek: sessionsPerWeek) { line in
            let session = line.remove(at: from)
            line.insert(session, at: to)
        }
    }

    /// Takes a finished workout out of the line, even one done ahead of its turn.
    /// Returns false when it wasn't waiting to be done, like an old session logged again.
    @discardableResult
    static func finish(_ position: ProgramPosition, in program: inout ProgramState, sessionsPerWeek: Int) -> Bool {
        var (line, resume) = load(program, sessionsPerWeek)
        if let index = line.firstIndex(of: position) {
            line.remove(at: index)
        } else {
            guard position >= resume else { return false }
            // Done early: the workouts before it stay in line.
            var steps = 0
            while resume != position {
                guard steps < 60 else { return false }
                line.append(resume)
                resume = ProgramEngine.advance(resume, sessionsPerWeek: sessionsPerWeek)
                steps += 1
            }
            resume = ProgramEngine.advance(resume, sessionsPerWeek: sessionsPerWeek)
        }
        save(line, resume, in: &program, sessionsPerWeek)
        return true
    }

    /// Call after the number of training days changes: the week now has different workouts,
    /// so a rearranged line goes back to the program's order and the position stays valid.
    static func fitToWeek(_ program: inout ProgramState, sessionsPerWeek: Int) {
        var position = ProgramEngine.position(of: program)
        if let order = program.order {
            if order.sessionsPerWeek == sessionsPerWeek { return }
            position = min(order.positions.min() ?? position, position)
        }
        if position.sessionInWeek >= sessionsPerWeek {
            // You've already done a full week's worth under the new schedule.
            position.sessionInWeek = sessionsPerWeek - 1
            position = ProgramEngine.advance(position, sessionsPerWeek: sessionsPerWeek)
        }
        save([], position, in: &program, sessionsPerWeek)
    }

    /// For the workout at `place`, the closest place in line holding each of the other workouts.
    static func alternatives(to place: Int, names: [String]) -> [Int] {
        guard names.indices.contains(place) else { return [] }
        var closest: [String: Int] = [:]
        for (index, name) in names.enumerated() where name != names[place] {
            if let found = closest[name], abs(found - place) <= abs(index - place) { continue }
            closest[name] = index
        }
        return closest.values.sorted()
    }

    // MARK: - Storage

    /// The rearranged workouts, and the program position everything after them continues from.
    private static func load(_ program: ProgramState, _ sessionsPerWeek: Int) -> (line: [ProgramPosition], resume: ProgramPosition) {
        var line: [ProgramPosition] = []
        var resume = ProgramEngine.position(of: program)
        if let order = program.order {
            if order.sessionsPerWeek == sessionsPerWeek {
                line = order.positions
            } else if let first = order.positions.min() {
                resume = min(first, resume)
            }
        }
        if resume.sessionInWeek >= sessionsPerWeek { resume.sessionInWeek = 0 }
        return (line, resume)
    }

    private static func save(_ line: [ProgramPosition], _ resume: ProgramPosition, in program: inout ProgramState,
                             _ sessionsPerWeek: Int) {
        var line = line
        var resume = resume
        // Whatever is back in the program's own order doesn't need remembering.
        while let last = line.last, ProgramEngine.advance(last, sessionsPerWeek: sessionsPerWeek) == resume {
            resume = last
            line.removeLast()
        }
        program.cycle = resume.cycle
        program.week = resume.week
        program.sessionInWeek = resume.sessionInWeek
        program.order = line.isEmpty ? nil : SessionOrder(sessionsPerWeek: sessionsPerWeek, positions: line)
    }

    private static func rearrange(_ program: inout ProgramState, through place: Int, sessionsPerWeek: Int,
                                  _ change: (inout [ProgramPosition]) -> Void) {
        var (line, resume) = load(program, sessionsPerWeek)
        while line.count <= place {
            line.append(resume)
            resume = ProgramEngine.advance(resume, sessionsPerWeek: sessionsPerWeek)
        }
        change(&line)
        save(line, resume, in: &program, sessionsPerWeek)
    }
}
