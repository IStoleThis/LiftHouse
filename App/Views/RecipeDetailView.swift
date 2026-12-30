import SwiftUI

struct RecipeDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let recipeId: String
    let mealId: String?

    @State private var browseServings: Double = 0
    @State private var showOptions = false
    @State private var editing: CustomRecipe?
    @State private var confirmDelete = false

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
                        Label("Switch", systemImage: "arrow.left.arrow.right")
                    }
                }
            }
            if let recipe = currentRecipe {
                ToolbarItem(placement: .primaryAction) {
                    recipeMenu(recipe)
                }
            }
        }
        .sheet(isPresented: $showOptions) {
            if let mealId = mealId {
                MealOptionsView(mealId: mealId)
                    .environmentObject(store)
            }
        }
        .sheet(item: $editing) { recipe in
            RecipeEditorView(recipe: recipe) { saved in
                // Your own version of a planned recipe takes its place in the plan.
                if let meal = meal, !meal.isLeftovers, meal.recipeId != saved.id {
                    store.replaceMeal(meal.id, with: saved.id)
                }
            }
            .environmentObject(store)
        }
        .confirmationDialog("Delete this recipe?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete recipe", role: .destructive) {
                let id = currentRecipe?.id
                dismiss()
                if let id = id { store.deleteRecipe(id) }
            }
        } message: {
            Text("Meals planned with it this week get the next best fit.")
        }
        .onAppear {
            if browseServings == 0 {
                browseServings = max(1, (1 + store.state.household.otherServings).rounded())
            }
        }
    }

    private func recipeMenu(_ recipe: Recipe) -> some View {
        Menu {
            if let mine = store.customRecipe(recipe.id) {
                Button {
                    editing = mine
                } label: {
                    Label("Edit recipe", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete recipe", systemImage: "trash")
                }
            } else {
                Button {
                    let servings = max(1, Int((1 + store.state.household.otherServings).rounded()))
                    editing = CustomRecipe(copying: recipe, from: store.foods, servings: servings, system: store.units)
                } label: {
                    Label("Make my own version", systemImage: "square.and.pencil")
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }

    private func content(_ recipe: Recipe) -> some View {
        let perServing = store.foods.nutrition(of: recipe)
        let leftovers = meal.flatMap { store.state.mealPlan?.leftoverLunch(after: $0) }
        let cookServings = (meal?.totalServings ?? browseServings) + (leftovers?.totalServings ?? 0)
        let costPerServing = store.foods.costPerServing(of: recipe, overrides: store.state.priceOverrides)
        let unpriced = store.foods.unpriced(in: recipe, overrides: store.state.priceOverrides)
        let unmeasured = store.customRecipe(recipe.id)?.entersNutrition == true ? [] : store.foods.withoutNutrition(in: recipe)

        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(recipe.name)
                        .font(.title2.weight(.bold))
                    HStack(spacing: 6) {
                        TagChip(text: "\(recipe.minutes) min", color: .secondary)
                        if recipe.isCustom { TagChip(text: "your recipe", color: Theme.recovery) }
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
                if recipe.items.isEmpty {
                    Text("None listed, so nothing goes on the grocery list.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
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
                if recipe.steps.isEmpty && recipe.tip == nil {
                    Text("No steps written down yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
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
                if !unmeasured.isEmpty { leftOut(unmeasured, "no nutrition info") }
            }

            Section("Cost") {
                servingRow("Per serving", store.costText(costPerServing, for: recipe))
                servingRow("This cook", store.costText(costPerServing * cookServings, for: recipe))
                if !unpriced.isEmpty { leftOut(unpriced, "no price") }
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

    private func leftOut(_ ingredients: [Ingredient], _ reason: String) -> some View {
        Text("Leaves out \(ingredients.map { $0.name.lowercased() }.joined(separator: ", ")) (\(reason) yet).")
            .font(.footnote)
            .foregroundStyle(.secondary)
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

/// Everything a planned meal could be instead: another day's meal, one of your recipes, or any other recipe.
struct MealOptionsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let mealId: String

    @State private var search = ""
    @State private var restOfWeek = false
    @State private var newRecipe: CustomRecipe?

    var body: some View {
        NavigationStack {
            List {
                if let meal = store.state.mealPlan?.meal(id: mealId) {
                    if search.trimmingCharacters(in: .whitespaces).isEmpty {
                        choices(for: meal)
                    } else {
                        searchResults
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search every recipe")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(item: $newRecipe) { recipe in
                RecipeEditorView(recipe: recipe) { saved in choose(saved.id) }
                    .environmentObject(store)
            }
        }
    }

    private var title: String {
        guard let meal = store.state.mealPlan?.meal(id: mealId) else { return "Switch meal" }
        return "\(weekday(meal, .abbreviated)) \(meal.slot.title.lowercased())"
    }

    // MARK: Sections

    @ViewBuilder private func choices(for meal: PlannedMeal) -> some View {
        let options = store.mealOptions(for: mealId)
        let mine = options.filter { $0.recipe.isCustom }
        let partners = store.tradePartners(for: mealId)

        if meal.day < 6 {
            Section {
                Toggle("Use for every \(meal.slot.title.lowercased()) through \(store.planDate(day: 6).formatted(.dateTime.weekday(.wide)))",
                       isOn: $restOfWeek)
            }
        }
        if !restOfWeek && !partners.isEmpty {
            Section {
                ForEach(partners) { partner in
                    Button {
                        finish { store.tradeMeals(mealId, with: partner.id) }
                    } label: {
                        HStack {
                            Text(store.foods.recipe(partner.recipeId)?.name ?? "Meal")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.primary)
                            Spacer()
                            Text(weekday(partner, .abbreviated))
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
            } header: {
                Text("Trade with another day")
            }
        }
        Section {
            ForEach(mine) { option in row(option) }
            Button {
                var recipe = CustomRecipe()
                recipe.slots = [meal.slot]
                newRecipe = recipe
            } label: {
                Label("Add your own recipe", systemImage: "plus.circle.fill")
            }
        } header: {
            Text("Your recipes")
        }
        Section {
            ForEach(options.filter { !$0.recipe.isCustom }) { option in row(option) }
        } header: {
            Text("Best fits")
        } footer: {
            Text("Best fits for your targets and budget are listed first. Search to use a recipe from another meal.")
        }
    }

    @ViewBuilder private var searchResults: some View {
        let words = search.lowercased().split(separator: " ")
        let found = store.mealOptions(for: mealId, anySlot: true).filter { option in
            let ingredients = option.recipe.items.compactMap { store.foods.ingredient($0.id)?.name }
            let text = ([option.recipe.name] + option.recipe.tags + ingredients).joined(separator: " ").lowercased()
            return words.allSatisfy { text.contains($0) }
        }
        if found.isEmpty {
            Text("No recipes match \u{201C}\(search)\u{201D}.")
                .foregroundStyle(Color.secondary)
        } else {
            Section {
                ForEach(found) { option in row(option) }
            }
        }
    }

    private func row(_ option: MealOption) -> some View {
        Button {
            choose(option.recipe.id)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(option.recipe.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text("You: \(ServingsText.text(option.userServings)) · \(Int(option.nutrition.kcal)) kcal · \(Int(option.nutrition.protein)) g protein")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                Text("\(store.costText(option.cost, for: option.recipe)) for this meal · \(option.recipe.minutes) min")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
        }
    }

    private func choose(_ recipeId: String) {
        finish {
            if restOfWeek, let meal = store.state.mealPlan?.meal(id: mealId) {
                store.replaceMeals(from: meal, with: recipeId)
            } else {
                store.replaceMeal(mealId, with: recipeId)
            }
        }
    }

    private func finish(_ change: () -> Void) {
        change()
        Haptics.success()
        dismiss()
    }

    private func weekday(_ meal: PlannedMeal, _ style: Date.FormatStyle.Symbol.Weekday) -> String {
        store.planDate(day: meal.day).formatted(.dateTime.weekday(style))
    }
}
