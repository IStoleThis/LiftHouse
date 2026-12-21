import Foundation

enum Aisle: String, Codable, CaseIterable, Identifiable {
    case produce
    case meat
    case dairy
    case bakery
    case pantry
    case frozen
    case staples

    var id: String { rawValue }

    var title: String {
        switch self {
        case .produce: return "Produce"
        case .meat: return "Meat & Deli"
        case .dairy: return "Dairy & Eggs"
        case .bakery: return "Bread & Tortillas"
        case .pantry: return "Pantry"
        case .frozen: return "Frozen"
        case .staples: return "Pantry Staples"
        }
    }

    var symbol: String {
        switch self {
        case .produce: return "leaf.fill"
        case .meat: return "flame.fill"
        case .dairy: return "drop.fill"
        case .bakery: return "basket.fill"
        case .pantry: return "shippingbox.fill"
        case .frozen: return "snowflake"
        case .staples: return "takeoutbag.and.cup.and.straw.fill"
        }
    }
}

enum MeasureUnit: String, Codable {
    case g
    case ml
    case piece
    case tsp
}

struct Measure: Codable, Equatable {
    var name: String
    var plural: String
    var size: Double
}

struct Nutrition: Equatable {
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0

    static func + (lhs: Nutrition, rhs: Nutrition) -> Nutrition {
        Nutrition(kcal: lhs.kcal + rhs.kcal,
                  protein: lhs.protein + rhs.protein,
                  carbs: lhs.carbs + rhs.carbs,
                  fat: lhs.fat + rhs.fat)
    }

    func scaled(_ factor: Double) -> Nutrition {
        Nutrition(kcal: kcal * factor, protein: protein * factor, carbs: carbs * factor, fat: fat * factor)
    }
}

struct Ingredient: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let aisle: Aisle
    let unit: MeasureUnit
    let single: String?
    let plural: String?
    /// Nutrition values are given per this many base units (100 g / 100 ml, or 1 piece / 1 tsp).
    let per: Double
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let packSize: Double
    let packLabel: String
    let defaultPrice: Double
    let byWeight: Bool
    let staple: Bool
    let gramsPerCup: Double?
    let measure: Measure?

    enum CodingKeys: String, CodingKey {
        case id, name, aisle, unit, single, plural, per, kcal
        case protein = "p"
        case carbs = "c"
        case fat = "f"
        case packSize, packLabel
        case defaultPrice = "price"
        case byWeight, staple
        case gramsPerCup = "cup"
        case measure
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        aisle = try c.decode(Aisle.self, forKey: .aisle)
        unit = try c.decode(MeasureUnit.self, forKey: .unit)
        single = try c.decodeIfPresent(String.self, forKey: .single)
        plural = try c.decodeIfPresent(String.self, forKey: .plural)
        per = try c.decode(Double.self, forKey: .per)
        kcal = try c.decode(Double.self, forKey: .kcal)
        protein = try c.decode(Double.self, forKey: .protein)
        carbs = try c.decode(Double.self, forKey: .carbs)
        fat = try c.decode(Double.self, forKey: .fat)
        packSize = try c.decode(Double.self, forKey: .packSize)
        packLabel = try c.decode(String.self, forKey: .packLabel)
        defaultPrice = try c.decode(Double.self, forKey: .defaultPrice)
        byWeight = try c.decodeIfPresent(Bool.self, forKey: .byWeight) ?? false
        staple = try c.decodeIfPresent(Bool.self, forKey: .staple) ?? false
        gramsPerCup = try c.decodeIfPresent(Double.self, forKey: .gramsPerCup)
        measure = try c.decodeIfPresent(Measure.self, forKey: .measure)
    }

    func nutrition(quantity: Double) -> Nutrition {
        let factor = quantity / per
        return Nutrition(kcal: kcal * factor, protein: protein * factor, carbs: carbs * factor, fat: fat * factor)
    }
}

struct RecipeItem: Decodable, Equatable {
    let id: String
    let qty: Double
}

struct Recipe: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let slots: [MealSlot]
    let goals: [Goal]
    let tags: [String]
    let minutes: Int
    let items: [RecipeItem]
    let steps: [String]
    let tip: String?

    var isKidFriendly: Bool { tags.contains("kid-friendly") }
}

private struct FoodFile: Decodable {
    let pricesNote: String?
    let ingredients: [Ingredient]
    let recipes: [Recipe]
}

enum FoodDatabaseError: Error {
    case unknownIngredient(recipe: String, ingredient: String)
}

/// The bundled ingredient and recipe catalog with nutrition precomputed per serving.
struct FoodDatabase {
    let ingredients: [Ingredient]
    let recipes: [Recipe]
    let pricesNote: String
    private let ingredientIndex: [String: Ingredient]
    private let recipeIndex: [String: Recipe]
    private let nutritionIndex: [String: Nutrition]

    init(data: Data) throws {
        let file = try JSONDecoder().decode(FoodFile.self, from: data)
        var ingredientIndex: [String: Ingredient] = [:]
        for ingredient in file.ingredients { ingredientIndex[ingredient.id] = ingredient }
        var recipeIndex: [String: Recipe] = [:]
        var nutritionIndex: [String: Nutrition] = [:]
        for recipe in file.recipes {
            var total = Nutrition()
            for item in recipe.items {
                guard let ingredient = ingredientIndex[item.id] else {
                    throw FoodDatabaseError.unknownIngredient(recipe: recipe.id, ingredient: item.id)
                }
                total = total + ingredient.nutrition(quantity: item.qty)
            }
            recipeIndex[recipe.id] = recipe
            nutritionIndex[recipe.id] = total
        }
        self.ingredients = file.ingredients
        self.recipes = file.recipes
        self.pricesNote = file.pricesNote ?? ""
        self.ingredientIndex = ingredientIndex
        self.recipeIndex = recipeIndex
        self.nutritionIndex = nutritionIndex
    }

    static func bundled() -> FoodDatabase {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "foods", withExtension: "json") else {
            fatalError("foods.json is missing from the app bundle")
        }
        do {
            let data = try Data(contentsOf: url)
            return try FoodDatabase(data: data)
        } catch {
            fatalError("foods.json could not be read: \(error)")
        }
    }

    func ingredient(_ id: String) -> Ingredient? { ingredientIndex[id] }
    func recipe(_ id: String) -> Recipe? { recipeIndex[id] }

    /// Nutrition for one standard serving.
    func nutrition(of recipe: Recipe) -> Nutrition { nutritionIndex[recipe.id] ?? Nutrition() }

    func nutrition(ofRecipeId id: String) -> Nutrition { nutritionIndex[id] ?? Nutrition() }

    func recipes(for slot: MealSlot) -> [Recipe] {
        recipes.filter { $0.slots.contains(slot) }
    }

    func price(of ingredient: Ingredient, overrides: [String: Double]) -> Double {
        if let custom = overrides[ingredient.id], custom >= 0 { return custom }
        return ingredient.defaultPrice
    }

    /// Cost of one standard serving, using the share of each package it uses.
    func costPerServing(of recipe: Recipe, overrides: [String: Double]) -> Double {
        var total = 0.0
        for item in recipe.items {
            guard let ingredient = ingredientIndex[item.id] else { continue }
            total += price(of: ingredient, overrides: overrides) / ingredient.packSize * item.qty
        }
        return total
    }
}

/// Turns ingredient quantities into kitchen-friendly text.
enum QuantityFormatter {
    static func fraction(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "0" }
        var whole = Int(value)
        let remainder = value - Double(whole)
        let options: [(Double, String)] = [
            (0, ""), (0.125, "⅛"), (0.25, "¼"), (1.0 / 3.0, "⅓"), (0.5, "½"),
            (2.0 / 3.0, "⅔"), (0.75, "¾"), (1, "")
        ]
        var best = options[0]
        for option in options where abs(option.0 - remainder) < abs(best.0 - remainder) {
            best = option
        }
        if best.0 == 1 { whole += 1 }
        let fractionText = best.0 == 1 ? "" : best.1
        if whole == 0 { return fractionText.isEmpty ? "⅛" : fractionText }
        return "\(whole)\(fractionText)"
    }

    private static func pieceName(_ ingredient: Ingredient, _ count: Double) -> String {
        let single = ingredient.single ?? ingredient.name.lowercased()
        let plural = ingredient.plural ?? single
        return count > 1.01 ? plural : single
    }

    /// Recipe-style amount, e.g. "1½ cups", "3 eggs", "6 oz".
    static func describe(_ quantity: Double, of ingredient: Ingredient, system: UnitSystem) -> String {
        if let measure = ingredient.measure {
            let count = quantity / measure.size
            return "\(fraction(count)) \(count > 1.01 ? measure.plural : measure.name)"
        }
        switch ingredient.unit {
        case .piece:
            return "\(fraction(quantity)) \(pieceName(ingredient, quantity))"
        case .tsp:
            return spoons(teaspoons: quantity)
        case .ml:
            if system == .metric {
                return quantity >= 1000
                    ? "\(Units.formatNumber(quantity / 1000, maxFractionDigits: 1)) L"
                    : "\(Int(roundTo(quantity, step: 5))) ml"
            }
            return volume(ml: quantity)
        case .g:
            if system == .metric {
                return quantity >= 1000
                    ? "\(Units.formatNumber(quantity / 1000, maxFractionDigits: 2)) kg"
                    : "\(Int(roundTo(quantity, step: quantity >= 50 ? 5 : 1))) g"
            }
            if let perCup = ingredient.gramsPerCup {
                return volume(ml: quantity / perCup * 236.6)
            }
            return weightImperial(grams: quantity)
        }
    }

    /// Shopping-style total, e.g. "2.4 lb", "7 bananas", "0.8 gal".
    static func shoppingAmount(_ quantity: Double, of ingredient: Ingredient, system: UnitSystem) -> String {
        switch ingredient.unit {
        case .piece:
            let count = Int((quantity - 0.001).rounded(.up))
            return "\(max(count, 1)) \(pieceName(ingredient, Double(max(count, 1))))"
        case .tsp:
            return spoons(teaspoons: quantity)
        case .ml:
            if system == .metric {
                return "\(Units.formatNumber(quantity / 1000, maxFractionDigits: 1)) L"
            }
            if quantity >= 946 { return "\(Units.formatNumber(quantity / 3785.4, maxFractionDigits: 1)) gal" }
            return volume(ml: quantity)
        case .g:
            if system == .metric {
                return quantity >= 1000
                    ? "\(Units.formatNumber(quantity / 1000, maxFractionDigits: 1)) kg"
                    : "\(Int(roundTo(quantity, step: 10))) g"
            }
            return weightImperial(grams: quantity)
        }
    }

    private static func weightImperial(grams: Double) -> String {
        let ounces = grams / 28.3495
        if ounces < 15.75 {
            return "\(Units.formatNumber(roundTo(ounces, step: 0.5), maxFractionDigits: 1)) oz"
        }
        return "\(Units.formatNumber(ounces / 16, maxFractionDigits: 1)) lb"
    }

    private static func volume(ml: Double) -> String {
        let teaspoons = ml / 4.929
        if teaspoons < 3 { return spoons(teaspoons: teaspoons) }
        let tablespoons = teaspoons / 3
        if tablespoons < 4 { return "\(fraction(roundTo(tablespoons, step: 0.5))) tbsp" }
        let cups = ml / 236.6
        return "\(fraction(roundTo(cups, step: 0.25))) cup\(cups > 1.1 ? "s" : "")"
    }

    private static func spoons(teaspoons: Double) -> String {
        if teaspoons >= 3 {
            return "\(fraction(roundTo(teaspoons / 3, step: 0.5))) tbsp"
        }
        return "\(fraction(roundTo(teaspoons, step: 0.125))) tsp"
    }

    static func roundTo(_ value: Double, step: Double) -> Double {
        guard step > 0 else { return value }
        let rounded = (value / step).rounded() * step
        return rounded == 0 ? step : rounded
    }
}
