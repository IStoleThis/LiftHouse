import SwiftUI

struct RecipeDetailView: View {
    @EnvironmentObject private var store: AppStore
    let recipeId: String
    let mealId: String?

    @State private var browseServings: Double = 0
    @State private var showOptions = false

    /// When opened from the plan, follow the meal (it can be swapped while open).
    private var meal: PlannedMeal? {
        guard let mealId = mealId else { return nil }
        return store.state.mealPlan?.meal(id: mealId)
    }

    private var currentRecipe: Recipe? {
        store.foods.recipe(meal?.recipeId ?? recipeId)
    }

    var body: some View {
        Group {
            if let recipe = currentRecipe {
                content(recipe)
            } else {
                Text("Recipe not found")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if meal != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showOptions = true
                    } label: {
                        Label("Swap", systemImage: "arrow.left.arrow.right")
                    }
                }
            }
        }
        .sheet(isPresented: $showOptions) {
            if let mealId = mealId {
                MealOptionsView(mealId: mealId)
                    .environmentObject(store)
            }
        }
        .onAppear {
            if browseServings == 0 {
                browseServings = max(1, (1 + store.state.household.otherServings).rounded())
            }
        }
    }

    private func content(_ recipe: Recipe) -> some View {
        let perServing = store.foods.nutrition(of: recipe)
        let leftovers = meal.flatMap { store.state.mealPlan?.leftoverLunch(after: $0) }
        let cookServings = (meal?.totalServings ?? browseServings) + (leftovers?.totalServings ?? 0)
        let costPerServing = store.foods.costPerServing(of: recipe, overrides: store.state.priceOverrides)

        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(recipe.name)
                        .font(.title2.weight(.bold))
                    HStack(spacing: 6) {
                        TagChip(text: "\(recipe.minutes) min", color: .secondary)
                        ForEach(recipe.tags.prefix(3), id: \.self) { tag in
                            TagChip(text: tag)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Servings") {
                if let meal = meal {
                    servingRow("You", ServingsText.text(meal.userServings))
                    if meal.householdServings > 0 {
                        servingRow(householdLabel, ServingsText.text(meal.householdServings))
                    }
                    if let lunch = leftovers {
                        servingRow("Tomorrow's leftover lunch", ServingsText.text(lunch.totalServings))
                    }
                    if meal.isLeftovers {
                        Text("This is last night's dinner, so there's nothing new to cook.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Stepper("Make \(ServingsText.text(browseServings))", value: $browseServings, in: 1...16, step: 1)
                }
                servingRow("Cook in total", ServingsText.text(cookServings))
                    .font(.headline)
            }

            Section("Ingredients") {
                ForEach(recipe.items, id: \.id) { item in
                    if let ingredient = store.foods.ingredient(item.id) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(QuantityFormatter.describe(item.qty * cookServings, of: ingredient, system: store.units))
                                .font(.body.weight(.semibold))
                                .frame(minWidth: 90, alignment: .leading)
                            Text(ingredient.name.lowercased())
                            Spacer()
                        }
                    }
                }
            }

            Section("Steps") {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 24, height: 24)
                            .background(Theme.accent.opacity(0.15), in: Circle())
                            .foregroundStyle(Theme.accent)
                        Text(step)
                    }
                    .padding(.vertical, 2)
                }
                if let tip = recipe.tip {
                    Label(tip, systemImage: "lightbulb")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Nutrition") {
                nutritionRow("Per serving", perServing)
                if let meal = meal {
                    nutritionRow("Your portion", perServing.scaled(meal.userServings))
                }
            }

            Section("Cost") {
                servingRow("Per serving", Units.money(costPerServing))
                servingRow("This cook", Units.money(costPerServing * cookServings))
            }
        }
    }

    private var householdLabel: String {
        let household = store.state.household
        var parts: [String] = []
        if household.adults > 0 { parts.append("\(household.adults) adult\(household.adults == 1 ? "" : "s")") }
        if household.kids > 0 { parts.append("\(household.kids) kid\(household.kids == 1 ? "" : "s")") }
        return parts.isEmpty ? "Household" : parts.joined(separator: " + ")
    }

    private func servingRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private func nutritionRow(_ title: String, _ nutrition: Nutrition) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            HStack {
                MacroStat(value: "\(Int(nutrition.kcal))", label: "kcal")
                MacroStat(value: "\(Int(nutrition.protein)) g", label: "protein", color: Theme.protein)
                MacroStat(value: "\(Int(nutrition.carbs)) g", label: "carbs", color: Theme.carbs)
                MacroStat(value: "\(Int(nutrition.fat)) g", label: "fat", color: Theme.fat)
            }
        }
        .padding(.vertical, 2)
    }
}

struct MealOptionsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let mealId: String
    @State private var sortOption: RecipeSortOption = .price
    @State private var ascending = true

    private var sortedOptions: [MealOption] {
        store.mealOptions(for: mealId).sorted { lhs, rhs in
            let left: Double
            let right: Double
            switch sortOption {
            case .price:
                left = lhs.cost
                right = rhs.cost
            case .time:
                left = Double(lhs.recipe.minutes)
                right = Double(rhs.recipe.minutes)
            case .calories:
                left = lhs.nutrition.kcal
                right = rhs.nutrition.kcal
            case .protein:
                left = lhs.nutrition.protein
                right = rhs.nutrition.protein
            }
            if left == right { return lhs.recipe.name.localizedCaseInsensitiveCompare(rhs.recipe.name) == .orderedAscending }
            return ascending ? left < right : left > right
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Menu {
                            Picker("Sort recipes by", selection: $sortOption) {
                                ForEach(RecipeSortOption.allCases) { option in
                                    Label(option.rawValue, systemImage: option.symbol).tag(option)
                                }
                            }
                        } label: {
                            Label("Sort: \\(sortOption.rawValue)", systemImage: sortOption.symbol)
                        }
                        Spacer()
                        Button {
                            ascending.toggle()
                        } label: {
                            Label(ascending ? "Lowest first" : "Highest first",
                                  systemImage: ascending ? "arrow.up" : "arrow.down")
                        }
                    }
                    ForEach(sortedOptions) { option in
                        Button {
                            store.replaceMeal(mealId, with: option.recipe.id)
                            Haptics.success()
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(option.recipe.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("You: \(ServingsText.text(option.userServings)) · \(Int(option.nutrition.kcal)) kcal · \(Int(option.nutrition.protein)) g protein")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(Units.money(option.cost)) for this meal · \(option.recipe.minutes) min")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Best fits for your targets and budget are listed first.")
                }
            }
            .navigationTitle("Swap meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
