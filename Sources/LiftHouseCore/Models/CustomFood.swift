import Foundation

/// Shared by the ingredients and recipes you add yourself.
enum CustomFood {
    /// Bundled ids never start with this, so yours can't clash with them.
    static let idPrefix = "my-"

    static func newId() -> String { idPrefix + UUID().uuidString }

    /// Keeps typed-in numbers in a range the rest of the app can safely calculate with.
    static func clean(_ value: Double, max limit: Double) -> Double {
        value.isFinite ? min(max(value, 0), limit) : 0
    }
}

/// How an amount was typed in: "1½ cups", "12 oz", "3".
enum AmountUnit: String, Codable, CaseIterable, Identifiable {
    case count
    /// The ingredient's own measure, like a scoop of protein powder.
    case scoop
    case tsp
    case tbsp
    case cup
    case flOz
    case ml
    case liter
    case oz
    case lb
    case g
    case kg

    var id: String { rawValue }

    private var milliliters: Double? {
        switch self {
        case .tsp: return 4.929
        case .tbsp: return 4.929 * 3
        case .cup: return 236.6
        case .flOz: return 29.574
        case .ml: return 1
        case .liter: return 1000
        default: return nil
        }
    }

    private var grams: Double? {
        switch self {
        case .oz: return 28.3495
        case .lb: return 28.3495 * 16
        case .g: return 1
        case .kg: return 1000
        default: return nil
        }
    }

    /// Base units (g, ml, pieces or tsp) in one of this unit, or nil when it can't measure that kind of thing.
    func factor(base: MeasureUnit, gramsPerCup: Double? = nil, scoop: Double? = nil) -> Double? {
        if self == .scoop { return scoop }
        switch base {
        case .piece:
            return self == .count ? 1 : nil
        case .tsp:
            return milliliters.map { $0 / 4.929 }
        case .ml:
            return milliliters
        case .g:
            if let grams = grams { return grams }
            guard let milliliters = milliliters, let gramsPerCup = gramsPerCup else { return nil }
            return milliliters / 236.6 * gramsPerCup
        }
    }

    /// `amount` of this unit in the ingredient's base unit.
    func baseQuantity(_ amount: Double, of ingredient: Ingredient) -> Double? {
        factor(base: ingredient.unit, gramsPerCup: ingredient.gramsPerCup, scoop: ingredient.measure?.size)
            .map { $0 * amount }
    }

    /// Units that make sense for something measured in `base`, the usual one first.
    static func options(base: MeasureUnit, hasCups: Bool = false, hasScoop: Bool = false, system: UnitSystem) -> [AmountUnit] {
        let imperial = system == .imperial
        let units: [AmountUnit]
        switch base {
        case .piece:
            units = [.count]
        case .tsp:
            units = [.tsp, .tbsp]
        case .ml:
            units = imperial ? [.cup, .tbsp, .tsp, .flOz, .ml, .liter] : [.ml, .liter, .tbsp, .tsp, .cup]
        case .g:
            let spoons: [AmountUnit] = hasCups ? [.cup, .tbsp, .tsp] : []
            units = imperial ? spoons + [.lb, .oz, .g, .kg] : [.g, .kg] + spoons + [.oz, .lb]
        }
        return hasScoop ? [.scoop] + units : units
    }

    static func options(for ingredient: Ingredient, system: UnitSystem) -> [AmountUnit] {
        options(base: ingredient.unit, hasCups: ingredient.gramsPerCup != nil, hasScoop: ingredient.measure != nil,
                system: system)
    }

    /// The unit a cook would use for this much of an ingredient.
    static func natural(for quantity: Double, of ingredient: Ingredient, system: UnitSystem) -> AmountUnit {
        if ingredient.measure != nil { return .scoop }
        func volume(_ ml: Double) -> AmountUnit {
            if ml < 14 { return .tsp }
            return ml < 58 ? .tbsp : .cup
        }
        switch ingredient.unit {
        case .piece: return .count
        case .tsp: return quantity < 3 ? .tsp : .tbsp
        case .ml:
            if system == .metric { return quantity < 1000 ? .ml : .liter }
            return volume(quantity)
        case .g:
            if system == .metric { return quantity < 1000 ? .g : .kg }
            if let gramsPerCup = ingredient.gramsPerCup { return volume(quantity / gramsPerCup * 236.6) }
            return quantity < 440 ? .oz : .lb
        }
    }

    /// "cups", "oz", "scoop"… Empty for a plain count.
    func label(_ amount: Double = 2, of ingredient: Ingredient? = nil) -> String {
        let many = amount > 1.01
        switch self {
        case .count: return ""
        case .scoop:
            guard let measure = ingredient?.measure else { return many ? "scoops" : "scoop" }
            return many ? measure.plural : measure.name
        case .cup: return many ? "cups" : "cup"
        case .flOz: return "fl oz"
        case .liter: return "L"
        case .tsp, .tbsp, .ml, .oz, .lb, .g, .kg: return rawValue
        }
    }

    /// The amount as you'd write it in a recipe: "1½ cups", "0.75 lb", "3".
    func text(_ amount: Double, of ingredient: Ingredient? = nil) -> String {
        let number: String
        switch self {
        case .count, .scoop, .tsp, .tbsp, .cup:
            number = QuantityFormatter.fraction(amount)
        case .flOz, .ml, .liter, .oz, .lb, .g, .kg:
            number = Units.formatNumber(amount, maxFractionDigits: 2)
        }
        let unit = label(amount, of: ingredient)
        return unit.isEmpty ? number : "\(number) \(unit)"
    }
}

/// An ingredient you added because it isn't in the bundled list. Only the name is required.
struct CustomIngredient: Codable, Hashable, Identifiable {
    var id = CustomFood.newId()
    var name = ""
    var aisle: Aisle = .pantry
    /// Measured by weight (g), volume (ml) or count (piece).
    var unit: MeasureUnit = .g
    /// What one package costs. 0 means you haven't said.
    var price: Double = 0
    var packAmount: Double = 1
    var packUnit: AmountUnit = .lb
    /// The nutrition below is for this much, like the serving size on a label.
    var labelAmount: Double = 100
    var labelUnit: AmountUnit = .g
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0

    /// A blank one measured by weight, in your units.
    static func new(named name: String, system: UnitSystem) -> CustomIngredient {
        var ingredient = CustomIngredient()
        ingredient.name = name
        if system == .metric { ingredient.packUnit = .kg }
        return ingredient
    }

    /// Switches between weight, volume and count, picking package and label sizes that fit.
    mutating func measure(by newUnit: MeasureUnit, system: UnitSystem) {
        guard newUnit != unit else { return }
        unit = newUnit
        switch newUnit {
        case .g:
            (packAmount, packUnit) = (1, system == .imperial ? .lb : .kg)
            (labelAmount, labelUnit) = (100, .g)
        case .ml:
            (packAmount, packUnit) = system == .imperial ? (16, .flOz) : (1, .liter)
            (labelAmount, labelUnit) = system == .imperial ? (1, .cup) : (100, .ml)
        case .piece, .tsp:
            (packAmount, packUnit) = (1, newUnit == .piece ? .count : .tsp)
            (labelAmount, labelUnit) = (1, packUnit)
        }
    }

    /// The form the planner, recipes and grocery list work with.
    var ingredient: Ingredient {
        func base(_ amount: Double, _ amountUnit: AmountUnit, or fallback: Double) -> Double {
            let value = CustomFood.clean(amount, max: 100_000) * (amountUnit.factor(base: unit) ?? 0)
            return value > 0.001 ? value : fallback
        }
        let isCount = unit == .piece
        let packSize = base(packAmount, packUnit, or: isCount ? 1 : 453.592)
        let packLabel: String
        if isCount {
            packLabel = packSize == 1 ? "each" : "\(Units.formatNumber(packSize, maxFractionDigits: 1))-count pack"
        } else {
            packLabel = "\(Units.formatNumber(packAmount, maxFractionDigits: 2)) \(packUnit.label(packAmount))"
        }
        return Ingredient(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            aisle: aisle,
            unit: unit,
            // No made-up plurals: amounts read "2", next to the name.
            single: "",
            plural: "",
            per: base(labelAmount, labelUnit, or: 1),
            kcal: CustomFood.clean(kcal, max: 10_000),
            protein: CustomFood.clean(protein, max: 2_000),
            carbs: CustomFood.clean(carbs, max: 2_000),
            fat: CustomFood.clean(fat, max: 2_000),
            packSize: packSize,
            packLabel: packLabel,
            defaultPrice: CustomFood.clean(price, max: 10_000),
            staple: aisle == .staples
        )
    }
}

/// One ingredient line of your recipe, kept the way you typed it.
struct CustomRecipeItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var ingredientId: String
    /// For the whole recipe, not per serving.
    var amount: Double
    var unit: AmountUnit
}

/// A recipe you typed in yourself.
struct CustomRecipe: Codable, Equatable, Identifiable {
    var id = CustomFood.newId()
    var name = ""
    var slots: [MealSlot] = []
    /// How many standard servings the amounts below make.
    var servings = 4
    var minutes = 30
    var items: [CustomRecipeItem] = []
    var steps: [String] = []
    var note = ""
    var tags: [String] = []
    /// Off = calculated from the ingredients. On = the per-serving numbers below.
    var entersNutrition = false
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    /// Let new meal plans pick this recipe on their own.
    var autoPlan = true

    static let servingsRange = 1...24

    var enteredNutrition: Nutrition {
        Nutrition(kcal: CustomFood.clean(kcal, max: 10_000), protein: CustomFood.clean(protein, max: 2_000),
                  carbs: CustomFood.clean(carbs, max: 2_000), fat: CustomFood.clean(fat, max: 2_000))
    }

    /// What's still missing before it can be saved, or nil when it's ready.
    var problem: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Give your recipe a name." }
        if slots.isEmpty { return "Pick at least one meal it's good for." }
        if items.isEmpty && !(entersNutrition && kcal > 0) {
            return "Add an ingredient, or enter the calories yourself."
        }
        return nil
    }

    /// Per-serving form used by the planner, the recipe page and the grocery list.
    func recipe(ingredient: (String) -> Ingredient?) -> Recipe {
        let makes = Double(min(max(servings, CustomRecipe.servingsRange.lowerBound), CustomRecipe.servingsRange.upperBound))
        var order: [String] = []
        var totals: [String: Double] = [:]
        for item in items {
            guard let match = ingredient(item.ingredientId),
                  let quantity = item.unit.baseQuantity(CustomFood.clean(item.amount, max: 100_000), of: match),
                  quantity > 0 else { continue }
            if totals[item.ingredientId] == nil { order.append(item.ingredientId) }
            totals[item.ingredientId, default: 0] += quantity
        }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return Recipe(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            slots: MealSlot.allCases.filter { slots.contains($0) },
            goals: Goal.allCases,
            tags: tags,
            minutes: min(max(minutes, 0), 1_440),
            items: order.map { RecipeItem(id: $0, qty: (totals[$0] ?? 0) / makes) },
            steps: steps,
            tip: trimmedNote.isEmpty ? nil : trimmedNote,
            autoPlan: autoPlan
        )
    }

    /// Turns typed or pasted text into steps: one per line, without the numbering or bullets.
    static func steps(from text: String) -> [String] {
        text.components(separatedBy: .newlines).compactMap { line in
            var step = line.trimmingCharacters(in: .whitespaces)
            if let bullet = step.first, "-*•–".contains(bullet) {
                step = String(step.dropFirst())
            } else {
                let digits = step.prefix { $0.isNumber }
                let rest = step.dropFirst(digits.count)
                // "2. Stir" and "2) Stir", but not "2 eggs" or "1.5 cups".
                if !digits.isEmpty, let mark = rest.first, ".)".contains(mark), rest.dropFirst().first?.isNumber != true {
                    step = String(rest.dropFirst())
                }
            }
            step = step.trimmingCharacters(in: .whitespaces)
            return step.isEmpty ? nil : step
        }
    }
}

extension CustomRecipe {
    /// Your own version of an existing recipe, ready to edit.
    init(copying recipe: Recipe, from db: FoodDatabase, servings: Int, system: UnitSystem) {
        self.init()
        let makes = min(max(servings, CustomRecipe.servingsRange.lowerBound), CustomRecipe.servingsRange.upperBound)
        name = "My \(recipe.name)"
        slots = recipe.slots
        self.servings = makes
        minutes = recipe.minutes
        items = recipe.items.compactMap { item in
            guard let ingredient = db.ingredient(item.id) else { return nil }
            let quantity = item.qty * Double(makes)
            let unit = AmountUnit.natural(for: quantity, of: ingredient, system: system)
            guard let one = unit.baseQuantity(1, of: ingredient), one > 0 else { return nil }
            return CustomRecipeItem(ingredientId: item.id, amount: quantity / one, unit: unit)
        }
        steps = recipe.steps
        note = recipe.tip ?? ""
        tags = recipe.tags
    }
}

// MARK: - Saving

extension KeyedDecodingContainer {
    /// The value for `key`, or `fallback` when it's missing or unreadable, so older saves keep loading.
    func value<T: Decodable>(_ key: Key, or fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }

    /// Reads a list, dropping only the entries that can't be read.
    func list<T: Decodable>(_ key: Key, of type: T.Type) -> [T] {
        value(key, or: [Readable<T>]()).compactMap { $0.value }
    }
}

private struct Readable<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

extension CustomIngredient {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        aisle = c.value(.aisle, or: aisle)
        unit = c.value(.unit, or: unit)
        price = c.value(.price, or: price)
        packAmount = c.value(.packAmount, or: packAmount)
        packUnit = c.value(.packUnit, or: packUnit)
        labelAmount = c.value(.labelAmount, or: labelAmount)
        labelUnit = c.value(.labelUnit, or: labelUnit)
        kcal = c.value(.kcal, or: kcal)
        protein = c.value(.protein, or: protein)
        carbs = c.value(.carbs, or: carbs)
        fat = c.value(.fat, or: fat)
    }
}

extension CustomRecipe {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        slots = c.list(.slots, of: MealSlot.self)
        servings = c.value(.servings, or: servings)
        minutes = c.value(.minutes, or: minutes)
        items = c.list(.items, of: CustomRecipeItem.self)
        steps = c.value(.steps, or: steps)
        note = c.value(.note, or: note)
        tags = c.value(.tags, or: tags)
        entersNutrition = c.value(.entersNutrition, or: entersNutrition)
        kcal = c.value(.kcal, or: kcal)
        protein = c.value(.protein, or: protein)
        carbs = c.value(.carbs, or: carbs)
        fat = c.value(.fat, or: fat)
        autoPlan = c.value(.autoPlan, or: autoPlan)
    }
}
