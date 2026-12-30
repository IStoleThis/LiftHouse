import Foundation

struct DayPlan: Identifiable, Equatable {
    var id: Date { date }
    let date: Date
    let isWorkoutDay: Bool
    /// For upcoming workout days: which upcoming session (0 = the next one).
    let sessionOffset: Int?
    let isCompleted: Bool
}

enum ScheduleEngine {
    /// Names a calendar day in `AppState.dayOverrides`, e.g. "2026-12-29".
    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Follows the weekly schedule unless you switched that date (`overrides`, true = workout).
    static func isWorkoutDay(_ date: Date, schedule: TrainingSchedule, overrides: [String: Bool] = [:], calendar: Calendar) -> Bool {
        if !overrides.isEmpty, let switched = overrides[dayKey(date, calendar: calendar)] { return switched }
        return schedule.workoutWeekdays.contains(calendar.component(.weekday, from: date))
    }

    static func didTrain(on date: Date, logs: [SessionLog], calendar: Calendar) -> Bool {
        logs.contains { calendar.isDate($0.date, inSameDayAs: date) }
    }

    /// The next `count` days starting today. Workout days are mapped to upcoming sessions in order,
    /// so a missed day never skips a workout: the plan simply waits for you.
    static func upcomingDays(from now: Date, count: Int, schedule: TrainingSchedule, overrides: [String: Bool] = [:],
                             logs: [SessionLog], calendar: Calendar) -> [DayPlan] {
        var result: [DayPlan] = []
        var offset = 0
        let today = calendar.startOfDay(for: now)
        for index in 0..<max(0, count) {
            guard let date = calendar.date(byAdding: .day, value: index, to: today) else { continue }
            if index == 0 && didTrain(on: date, logs: logs, calendar: calendar) {
                result.append(DayPlan(date: date, isWorkoutDay: true, sessionOffset: nil, isCompleted: true))
                continue
            }
            if isWorkoutDay(date, schedule: schedule, overrides: overrides, calendar: calendar) {
                result.append(DayPlan(date: date, isWorkoutDay: true, sessionOffset: offset, isCompleted: false))
                offset += 1
            } else {
                result.append(DayPlan(date: date, isWorkoutDay: false, sessionOffset: nil, isCompleted: false))
            }
        }
        return result
    }

    /// Start (midnight) of the 7-day meal-plan week containing `date`, beginning on `startWeekday`.
    static func planWeekStart(for date: Date, startWeekday: Int, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: today)
        let back = (weekday - startWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: -back, to: today) ?? today
    }

    static func dayIndex(of date: Date, inWeekStarting start: Date, calendar: Calendar) -> Int? {
        let from = calendar.startOfDay(for: start)
        let to = calendar.startOfDay(for: date)
        guard let days = calendar.dateComponents([.day], from: from, to: to).day else { return nil }
        return (0..<7).contains(days) ? days : nil
    }

    private static func count(_ logs: [SessionLog], in interval: DateInterval) -> Int {
        logs.filter { $0.date >= interval.start && $0.date < interval.end }.count
    }

    /// Workouts planned in the week starting at `start`, counting days you switched.
    private static func planned(inWeekFrom start: Date, schedule: TrainingSchedule, overrides: [String: Bool], calendar: Calendar) -> Int {
        guard !overrides.isEmpty else { return schedule.daysPerWeek }
        return (0..<7).filter { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return false }
            return isWorkoutDay(date, schedule: schedule, overrides: overrides, calendar: calendar)
        }.count
    }

    static func weekProgress(logs: [SessionLog], schedule: TrainingSchedule, overrides: [String: Bool] = [:], now: Date,
                             calendar: Calendar) -> (done: Int, planned: Int) {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else { return (0, schedule.daysPerWeek) }
        return (count(logs, in: interval),
                planned(inWeekFrom: interval.start, schedule: schedule, overrides: overrides, calendar: calendar))
    }

    /// Consecutive weeks (ending now) in which you hit your planned number of workouts.
    /// The current week only counts once it's complete, so it never breaks mid-week.
    /// A week you switched entirely to rest doesn't count either way.
    static func weekStreak(logs: [SessionLog], schedule: TrainingSchedule, overrides: [String: Bool] = [:], now: Date,
                           calendar: Calendar) -> Int {
        guard let current = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        func target(_ week: DateInterval) -> Int {
            planned(inWeekFrom: week.start, schedule: schedule, overrides: overrides, calendar: calendar)
        }
        let thisWeek = count(logs, in: current)
        var streak = thisWeek > 0 && thisWeek >= target(current) ? 1 : 0
        var cursor = current.start
        for _ in 0..<520 {
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: cursor),
                  let previous = calendar.dateInterval(of: .weekOfYear, for: previousDay) else { break }
            let done = count(logs, in: previous)
            guard done >= target(previous) else { break }
            if done > 0 { streak += 1 }
            cursor = previous.start
        }
        return streak
    }

    static func daysSinceLastWorkout(logs: [SessionLog], now: Date, calendar: Calendar) -> Int? {
        guard let last = logs.map({ $0.date }).max() else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day
    }
}
