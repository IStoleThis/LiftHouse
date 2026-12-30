import Foundation

/// Switches single days between workout and rest, and workouts between days.
/// The weekly schedule itself never changes here.
enum DayEditor {
    /// You can switch days this far ahead, starting today.
    static let window = 7

    static func upcomingDays(_ state: AppState, count: Int, now: Date, calendar: Calendar) -> [DayPlan] {
        ScheduleEngine.upcomingDays(from: now, count: count, schedule: state.schedule, overrides: state.dayOverrides,
                                    logs: state.logs, calendar: calendar)
    }

    /// Makes one date a workout or a rest day. The workouts stay in line: they shift to the days that are left.
    static func setWorkoutDay(_ isWorkout: Bool, on date: Date, in state: inout AppState, calendar: Calendar) {
        let usual = ScheduleEngine.isWorkoutDay(date, schedule: state.schedule, calendar: calendar)
        // Back to the usual day: nothing to remember.
        state.dayOverrides[ScheduleEngine.dayKey(date, calendar: calendar)] = isWorkout == usual ? nil : isWorkout
    }

    /// Trades a workout day with a rest day. Every other day keeps the workout it had.
    static func moveWorkout(from: Date, to: Date, in state: inout AppState, now: Date, calendar: Calendar) {
        func place(on date: Date) -> Int? {
            upcomingDays(state, count: window * 2, now: now, calendar: calendar)
                .first { calendar.isDate($0.date, inSameDayAs: date) }?.sessionOffset
        }
        guard let old = place(on: from), place(on: to) == nil else { return }
        let before = state.dayOverrides
        setWorkoutDay(false, on: from, in: &state, calendar: calendar)
        setWorkoutDay(true, on: to, in: &state, calendar: calendar)
        guard let new = place(on: to) else {
            // That day can't take a workout (already trained, or out of range).
            state.dayOverrides = before
            return
        }
        SessionQueue.move(old, to: new, in: &state.program, sessionsPerWeek: state.sessionsPerWeek)
    }

    /// Forgets switched days from long ago. A year is kept because the week streak looks back.
    static func prune(_ state: inout AppState, now: Date, calendar: Calendar) {
        guard let cutoff = calendar.date(byAdding: .day, value: -370, to: now) else { return }
        let oldest = ScheduleEngine.dayKey(cutoff, calendar: calendar)
        state.dayOverrides = state.dayOverrides.filter { $0.key >= oldest }
    }
}
