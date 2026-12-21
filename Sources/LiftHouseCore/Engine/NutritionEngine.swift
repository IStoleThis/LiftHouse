import Foundation

struct NutritionTargets: Equatable {
    var bmr: Double
    var tdee: Double
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    /// Expected weight change per week from the calorie difference (kg, negative = loss).
    var weeklyChangeKg: Double
}

struct SlotTarget: Equatable {
    var calories: Double
    var protein: Double
}

enum NutritionEngine {
    /// Mifflin-St Jeor BMR, an activity multiplier for TDEE, then a goal adjustment.
    static func targets(for profile: BodyProfile) -> NutritionTargets {
        let weightKg = min(max(profile.weightKg, 35), 300)
        let heightCm = min(max(profile.heightCm, 120), 230)
        let age = min(max(profile.age, 18), 90)
        let sexConstant: Double = profile.sex == .male ? 5 : -161
        let bmr = 10 * weightKg + 6.25 * heightCm - 5 * Double(age) + sexConstant
        let tdee = bmr * profile.activity.multiplier

        var calories: Double
        switch profile.goal {
        case .cut:
            calories = tdee - min(tdee * 0.20, 750)
            let floor = max(bmr, profile.sex == .male ? 1500 : 1200)
            calories = max(calories, floor)
        case .maintain:
            calories = tdee
        case .bulk:
            calories = tdee + min(max(tdee * 0.10, 250), 450)
        }
        calories = (calories / 10).rounded() * 10

        // Protein from a reference weight so very heavy users don't get an absurd target.
        let heightM = heightCm / 100
        let referenceKg = min(weightKg, 27 * heightM * heightM)
        let proteinPerKg = profile.goal == .cut ? 2.2 : 1.8
        let protein = (referenceKg * proteinPerKg).rounded()

        var fat = max(calories * 0.27 / 9, 0.6 * referenceKg).rounded()
        var carbs = (calories - protein * 4 - fat * 9) / 4
        if carbs < 50 {
            carbs = 50
            fat = max(0, (calories - protein * 4 - carbs * 4) / 9).rounded()
        }
        carbs = carbs.rounded()

        let weeklyChangeKg = (calories - tdee) * 7 / 7700
        return NutritionTargets(bmr: bmr, tdee: tdee, calories: calories, protein: protein,
                                carbs: carbs, fat: fat, weeklyChangeKg: weeklyChangeKg)
    }

    static func slotShares(includeSnack: Bool) -> [MealSlot: Double] {
        includeSnack
            ? [.breakfast: 0.25, .lunch: 0.30, .dinner: 0.33, .snack: 0.12]
            : [.breakfast: 0.28, .lunch: 0.34, .dinner: 0.38]
    }

    static func slotTargets(_ targets: NutritionTargets, includeSnack: Bool) -> [MealSlot: SlotTarget] {
        var result: [MealSlot: SlotTarget] = [:]
        for (slot, share) in slotShares(includeSnack: includeSnack) {
            result[slot] = SlotTarget(calories: (targets.calories * share / 10).rounded() * 10,
                                      protein: (targets.protein * share).rounded())
        }
        return result
    }
}
