import Foundation

/// Launch arguments used by the CI screenshot job (`xcrun simctl launch ... -demo -tab 2`).
/// Normal launches never pass these.
enum LaunchOptions {
    private static let arguments = ProcessInfo.processInfo.arguments

    /// Seed a sample profile, household and history on a fresh install.
    static var isDemo: Bool { arguments.contains("-demo") }

    /// Tab to open on launch (0 = Today ... 4 = Me).
    static var initialTab: Int {
        guard let index = arguments.firstIndex(of: "-tab"), index + 1 < arguments.count,
              let tab = Int(arguments[index + 1]) else { return 0 }
        return min(max(tab, 0), 4)
    }

    /// Open the next workout straight away.
    static var openWorkout: Bool { arguments.contains("-workout") }

    /// A sheet to open on launch (`-sheet recipe`, `ingredients`, `meal`, `workout` or `rest`).
    static var sheet: String? {
        guard let index = arguments.firstIndex(of: "-sheet"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}
