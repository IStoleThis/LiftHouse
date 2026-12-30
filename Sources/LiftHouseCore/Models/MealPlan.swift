import Foundation

enum MealSlot: String, Codable, CaseIterable, Identifiable {
    case breakfast
    case lunch
    case dinner
    case snack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .breakfast: return "Breakfast"
        case .lunch: return "Lunch"
        case .dinner: return "Dinner"
        case .snack: return "Snack"
        }
    }

    var symbol: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "leaf.fill"
        }
    }
}

struct PlannedMeal: Codable, Equatable, Identifiable {
    var id: String
    /// 0 = first day of the plan week (your shopping day).
    var day: Int
    var slot: MealSlot
    var recipeId: String
    /// How many standard servings you eat (scaled to your calorie target).
    var userServings: Double
    /// Standard servings for everyone else at this meal.
    var householdServings: Double
    /// Lunch made from last night's dinner: nothing new to cook.
    var isLeftovers: Bool = false
    /// True when you chose this meal yourself. Optional so older saves still load.
    var picked: Bool?

    var totalServings: Double { userServings + householdServings }
    /// A meal you chose stays put when the plan is rebuilt.
    var isPicked: Bool { picked == true }
}

struct MealPlan: Codable, Equatable {
    var weekStart: Date
    var meals: [PlannedMeal]
    var seed: UInt64
    /// Snapshot of the inputs the plan was built from; when it changes the plan is stale.
    var inputsKey: String

    func meals(onDay day: Int) -> [PlannedMeal] {
        meals.filter { $0.day == day }.sorted { lhs, rhs in
            let order = MealSlot.allCases
            return (order.firstIndex(of: lhs.slot) ?? 0) < (order.firstIndex(of: rhs.slot) ?? 0)
        }
    }

    func meal(id: String) -> PlannedMeal? { meals.first { $0.id == id } }

    /// The lunch (if any) that eats tomorrow from this dinner's pot.
    func leftoverLunch(after dinner: PlannedMeal) -> PlannedMeal? {
        guard dinner.slot == .dinner else { return nil }
        return meals.first { $0.day == dinner.day + 1 && $0.slot == .lunch && $0.isLeftovers && $0.recipeId == dinner.recipeId }
    }
}
