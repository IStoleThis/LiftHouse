import Foundation

struct ShoppingItem: Identifiable, Equatable {
    var id: String { ingredient.id }
    let ingredient: Ingredient
    /// Total needed for the week, in the ingredient's base unit.
    let amount: Double
    /// Packages to buy (for items sold by weight this is 0 and `buyAmount` is used).
    let packs: Int
    let buyAmount: Double
    /// What you pay at the register for this item.
    let checkoutCost: Double
    /// What this week's meals actually use (leftover package contents carry over).
    let usedCost: Double
    /// False for an ingredient you added without a price: it's on the list, but not in the totals.
    var isPriced = true

    var isStaple: Bool { ingredient.staple }
}

struct ShoppingList: Equatable {
    var items: [ShoppingItem]

    var usedCost: Double { items.reduce(0) { $0 + $1.usedCost } }

    func items(in aisle: Aisle) -> [ShoppingItem] {
        items.filter { $0.ingredient.aisle == aisle }
    }

    /// Register total, skipping items you already have and staples you don't need to restock.
    func checkoutCost(have: Set<String>, neededStaples: Set<String>) -> Double {
        items.reduce(0) { sum, item in
            if item.isStaple { return neededStaples.contains(item.id) ? sum + item.checkoutCost : sum }
            return have.contains(item.id) ? sum : sum + item.checkoutCost
        }
    }

    /// Part of the checkout that this week's meals don't use (whole bags, jars and tubs).
    func leftoverValue(have: Set<String>, neededStaples: Set<String>) -> Double {
        items.reduce(0) { sum, item in
            let counted = item.isStaple ? neededStaples.contains(item.id) : !have.contains(item.id)
            return counted ? sum + max(0, item.checkoutCost - item.usedCost) : sum
        }
    }

    func plainText(system: UnitSystem, have: Set<String>, neededStaples: Set<String>) -> String {
        var lines: [String] = []
        for aisle in Aisle.allCases {
            let list = items(in: aisle).filter { item in
                item.isStaple ? neededStaples.contains(item.id) : !have.contains(item.id)
            }
            if list.isEmpty { continue }
            lines.append(aisle.title.uppercased())
            for item in list {
                lines.append("☐ \(item.ingredient.name): \(ShoppingListBuilder.purchaseText(item, system: system))")
            }
            lines.append("")
        }
        lines.append("Estimated total: \(Units.money(checkoutCost(have: have, neededStaples: neededStaples)))")
        return lines.joined(separator: "\n")
    }
}

enum ShoppingListBuilder {
    static func build(plan: MealPlan, db: FoodDatabase, prices: [String: Double]) -> ShoppingList {
        var totals: [String: Double] = [:]
        for meal in plan.meals {
            guard let recipe = db.recipe(meal.recipeId) else { continue }
            for item in recipe.items {
                totals[item.id, default: 0] += item.qty * meal.totalServings
            }
        }
        var items: [ShoppingItem] = []
        for (id, amount) in totals where amount > 0 {
            guard let ingredient = db.ingredient(id) else { continue }
            let price = db.price(of: ingredient, overrides: prices)
            let isPriced = db.isPriceKnown(ingredient, overrides: prices)
            let unitPrice = price / ingredient.packSize
            if ingredient.byWeight {
                let step = ingredient.packSize / 4
                let buy = (amount / step - 1e-9).rounded(.up) * step
                items.append(ShoppingItem(ingredient: ingredient, amount: amount, packs: 0, buyAmount: buy,
                                          checkoutCost: buy * unitPrice, usedCost: amount * unitPrice, isPriced: isPriced))
            } else {
                let packs = max(1, Int((amount / ingredient.packSize - 1e-9).rounded(.up)))
                items.append(ShoppingItem(ingredient: ingredient, amount: amount, packs: packs,
                                          buyAmount: Double(packs) * ingredient.packSize,
                                          checkoutCost: Double(packs) * price, usedCost: amount * unitPrice, isPriced: isPriced))
            }
        }
        let aisleOrder = Aisle.allCases
        items.sort { lhs, rhs in
            let left = aisleOrder.firstIndex(of: lhs.ingredient.aisle) ?? 0
            let right = aisleOrder.firstIndex(of: rhs.ingredient.aisle) ?? 0
            if left != right { return left < right }
            return lhs.ingredient.name < rhs.ingredient.name
        }
        return ShoppingList(items: items)
    }

    /// e.g. "need 2.3 lb · buy ≈ 2.5 lb" or "need 1¼ cups · buy 1 × 2 lb bag".
    static func purchaseText(_ item: ShoppingItem, system: UnitSystem) -> String {
        let need = QuantityFormatter.shoppingAmount(item.amount, of: item.ingredient, system: system)
        // No price means nobody has said what a package is, so don't guess at one.
        if !item.isPriced { return need }
        if item.ingredient.byWeight {
            let buy = QuantityFormatter.shoppingAmount(item.buyAmount, of: item.ingredient, system: system)
            return buy == need ? "≈ \(buy)" : "\(need) (buy ≈ \(buy))"
        }
        if item.ingredient.unit == .piece && item.ingredient.packSize == 1 {
            return need
        }
        return "\(need) · \(item.packs) × \(item.ingredient.packLabel)"
    }
}
