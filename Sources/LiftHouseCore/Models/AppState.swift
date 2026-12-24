import Foundation

/// Everything the app persists, saved as one JSON file.
struct AppState: Codable, Equatable {
    var schemaVersion = 1
    var onboarded = false
    var units: UnitSystem = .imperial
    var profile = BodyProfile()
    var trainingMode: TrainingMode = .strength
    var strength = StrengthProfile()
    var equipment = Equipment()
    var schedule = TrainingSchedule()
    var household = Household()
    /// Price per package, keyed by ingredient id.
    var priceOverrides: [String: Double] = [:]
    var program = ProgramState()
    var logs: [SessionLog] = []
    var weightLog: [WeightEntry] = []
    var mealPlan: MealPlan?
    var shoppingChecked: Set<String> = []
    var shoppingHave: Set<String> = []
    var stapleNeeds: Set<String> = []
    /// Start-of-day dates of recovery days you ticked off.
    var recoveryDone: [Date] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case schemaVersion, onboarded, units, profile, trainingMode, strength, equipment, schedule, household
        case priceOverrides, program, logs, weightLog, mealPlan
        case shoppingChecked, shoppingHave, stapleNeeds, recoveryDone
    }

    /// Lenient decoding: any missing or unreadable section falls back to its default
    /// instead of throwing away the whole file.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decode(Int.self, forKey: .schemaVersion)) ?? 1
        onboarded = (try? c.decode(Bool.self, forKey: .onboarded)) ?? false
        units = (try? c.decode(UnitSystem.self, forKey: .units)) ?? .imperial
        profile = (try? c.decode(BodyProfile.self, forKey: .profile)) ?? BodyProfile()
        trainingMode = (try? c.decode(TrainingMode.self, forKey: .trainingMode)) ?? .strength
        strength = (try? c.decode(StrengthProfile.self, forKey: .strength)) ?? StrengthProfile()
        equipment = (try? c.decode(Equipment.self, forKey: .equipment)) ?? Equipment()
        schedule = (try? c.decode(TrainingSchedule.self, forKey: .schedule)) ?? TrainingSchedule()
        household = (try? c.decode(Household.self, forKey: .household)) ?? Household()
        priceOverrides = (try? c.decode([String: Double].self, forKey: .priceOverrides)) ?? [:]
        program = (try? c.decode(ProgramState.self, forKey: .program)) ?? ProgramState()
        logs = (try? c.decode([SessionLog].self, forKey: .logs)) ?? []
        weightLog = (try? c.decode([WeightEntry].self, forKey: .weightLog)) ?? []
        mealPlan = try? c.decode(MealPlan.self, forKey: .mealPlan)
        shoppingChecked = (try? c.decode(Set<String>.self, forKey: .shoppingChecked)) ?? []
        shoppingHave = (try? c.decode(Set<String>.self, forKey: .shoppingHave)) ?? []
        stapleNeeds = (try? c.decode(Set<String>.self, forKey: .stapleNeeds)) ?? []
        recoveryDone = (try? c.decode([Date].self, forKey: .recoveryDone)) ?? []
    }
}
