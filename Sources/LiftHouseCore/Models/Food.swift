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

    init(id: String, name: String, aisle: Aisle, unit: MeasureUnit, single: String?, plural: String?, per: Double,
         kcal: Double, protein: Double, carbs: Double, fat: Double, packSize: Double, packLabel: String,
         defaultPrice: Double, byWeight: Bool = false, staple: Bool = false, gramsPerCup: Double? = nil,
         measure: Measure? = nil) {
        self.id = id
        self.name = name
        self.aisle = aisle
        self.unit = unit
        self.single = single
        self.plural = plural
        self.per = per
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.packSize = packSize
        self.packLabel = packLabel
        self.defaultPrice = defaultPrice
        self.byWeight = byWeight
        self.staple = staple
        self.gramsPerCup = gramsPerCup
        self.measure = measure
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

    /// One you added, rather than one from the bundled list.
    var isCustom: Bool { id.hasPrefix(CustomFood.idPrefix) }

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
    /// Whether new meal plans may pick it on their own.
    var autoPlan = true

    // `autoPlan` isn't in foods.json: every bundled recipe can be planned.
    enum CodingKeys: String, CodingKey {
        case id, name, slots, goals, tags, minutes, items, steps, tip
    }

    var isKidFriendly: Bool { tags.contains("kid-friendly") }
    /// One you added, rather than one from the bundled list.
    var isCustom: Bool { id.hasPrefix(CustomFood.idPrefix) }
}

private struct FoodFile: Decodable {
    let pricesNote: String?
    let ingredients: [Ingredient]
    let recipes: [Recipe]
}

enum FoodDatabaseError: Error {
    case unknownIngredient(recipe: String, ingredient: String)
}

/// The ingredient and recipe catalog (bundled, plus anything you added) with nutrition precomputed per serving.
struct FoodDatabase {
    let ingredients: [Ingredient]
    let recipes: [Recipe]
    let pricesNote: String
    private let ingredientIndex: [String: Ingredient]
    private let recipeIndex: [String: Recipe]
    private let nutritionIndex: [String: Nutrition]

    init(data: Data) throws {
        let file = try JSONDecoder().decode(FoodFile.self, from: data)
        let known = Set(file.ingredients.map { $0.id })
        for recipe in file.recipes {
            if let missing = recipe.items.first(where: { !known.contains($0.id) }) {
                throw FoodDatabaseError.unknownIngredient(recipe: recipe.id, ingredient: missing.id)
            }
        }
        self.init(ingredients: file.ingredients, recipes: file.recipes, pricesNote: file.pricesNote ?? "", entered: [:])
    }

    /// `entered` holds per-serving nutrition you typed in, which wins over what the ingredients add up to.
    private init(ingredients: [Ingredient], recipes: [Recipe], pricesNote: String, entered: [String: Nutrition]) {
        var ingredientIndex: [String: Ingredient] = [:]
        for ingredient in ingredients { ingredientIndex[ingredient.id] = ingredient }
        var recipeIndex: [String: Recipe] = [:]
        var nutritionIndex: [String: Nutrition] = [:]
        for recipe in recipes {
            recipeIndex[recipe.id] = recipe
            nutritionIndex[recipe.id] = entered[recipe.id] ?? recipe.items.reduce(Nutrition()) { total, item in
                total + (ingredientIndex[item.id]?.nutrition(quantity: item.qty) ?? Nutrition())
            }
        }
        self.ingredients = ingredients
        self.recipes = recipes
        self.pricesNote = pricesNote
        self.ingredientIndex = ingredientIndex
        self.recipeIndex = recipeIndex
        self.nutritionIndex = nutritionIndex
    }

    /// This catalog plus the ingredients and recipes you added.
    func adding(ingredients mine: [CustomIngredient], recipes myRecipes: [CustomRecipe]) -> FoodDatabase {
        let allIngredients = ingredients + mine.map { $0.ingredient }
        var index = ingredientIndex
        for ingredient in allIngredients { index[ingredient.id] = ingredient }
        var entered: [String: Nutrition] = [:]
        for recipe in myRecipes where recipe.entersNutrition { entered[recipe.id] = recipe.enteredNutrition }
        return FoodDatabase(ingredients: allIngredients, recipes: recipes + myRecipes.map { $0.recipe { index[$0] } },
                            pricesNote: pricesNote, entered: entered)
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

    /// False for an ingredient you added without saying what it costs.
    func isPriceKnown(_ ingredient: Ingredient, overrides: [String: Double]) -> Bool {
        overrides[ingredient.id] != nil || ingredient.defaultPrice > 0
    }

    /// Ingredients the recipe's cost leaves out because nobody has priced them (staples are too small to matter).
    func unpriced(in recipe: Recipe, overrides: [String: Double]) -> [Ingredient] {
        recipe.items.compactMap { ingredientIndex[$0.id] }.filter { !$0.staple && !isPriceKnown($0, overrides: overrides) }
    }

    /// False when `costPerServing` leaves something out, so a recipe is never picked for looking cheap.
    func isCostKnown(_ recipe: Recipe, overrides: [String: Double]) -> Bool {
        !recipe.items.isEmpty && unpriced(in: recipe, overrides: overrides).isEmpty
    }

    /// Your own ingredients in the recipe that have no nutrition numbers yet.
    func withoutNutrition(in recipe: Recipe) -> [Ingredient] {
        recipe.items.compactMap { ingredientIndex[$0.id] }.filter {
            $0.isCustom && !$0.staple && $0.kcal == 0 && $0.protein == 0 && $0.carbs == 0 && $0.fat == 0
        }
    }

    /// What a recipe you're still editing comes to per serving.
    func nutrition(ofDraft draft: CustomRecipe) -> Nutrition {
        if draft.entersNutrition { return draft.enteredNutrition }
        return draft.recipe { ingredientIndex[$0] }.items.reduce(Nutrition()) { total, item in
            total + (ingredientIndex[item.id]?.nutrition(quantity: item.qty) ?? Nutrition())
        }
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

    private static func counted(_ count: String, _ name: String) -> String {
        name.isEmpty ? count : "\(count) \(name)"
    }

    /// Recipe-style amount, e.g. "1½ cups", "3 eggs", "6 oz".
    static func describe(_ quantity: Double, of ingredient: Ingredient, system: UnitSystem) -> String {
        if let measure = ingredient.measure {
            let count = quantity / measure.size
            return "\(fraction(count)) \(count > 1.01 ? measure.plural : measure.name)"
        }
        switch ingredient.unit {
        case .piece:
            return counted(fraction(quantity), pieceName(ingredient, quantity))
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
            let count = max(Int((quantity - 0.001).rounded(.up)), 1)
            return counted("\(count)", pieceName(ingredient, Double(count)))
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


/// Conservative ingredient-name and aisle screening for recipe browsing.
/// It is a convenience filter, not a guarantee that a recipe is allergy-safe.
enum RecipeDietaryFilter {
    static func allows(_ recipe: Recipe, in database: FoodDatabase,
                       preference: DietaryPreference, excluding ingredientIDs: Set<String>) -> Bool {
        let meatWords = ["beef", "pork", "chicken", "turkey", "bacon", "ham", "sausage",
                         "fish", "salmon", "tuna", "shrimp", "crab", "anchovy", "gelatin"]
        let animalProductWords = ["milk", "cheese", "yogurt", "butter", "cream", "whey",
                                  "casein", "egg", "honey", "gelatin"]
        for item in recipe.items {
            guard let ingredient = database.ingredient(item.id) else { continue }
            if ingredientIDs.contains(ingredient.id) { return false }
            let name = ingredient.name.lowercased()
            let containsMeat = ingredient.aisle == .meat || meatWords.contains { name.contains($0) }
            let containsAnimalProduct = containsMeat || ingredient.aisle == .dairy ||
                animalProductWords.contains { name.contains($0) }
            switch preference {
            case .anything:
                break
            case .vegetarian:
                if containsMeat { return false }
            case .vegan:
                if containsAnimalProduct { return false }
            }
        }
        return true
    }
}
