import SwiftUI

struct MealsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selectedDay = 0
    @State private var confirmNewPlan = false
    @State private var switching: PlannedMeal?
    @State private var editing: CustomRecipe?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    TargetsCard()
                    if store.isMealPlanStale {
                        staleBanner
                    }
                    DayPicker(selected: $selectedDay)
                    dayMeals
                    weekSummary
                    HStack(spacing: 10) {
                        NavigationLink {
                            RecipeBrowser()
                        } label: {
                            Label("Recipes", systemImage: "book.fill")
                                .frame(maxWidth: .infinity)
                        }
                        NavigationLink {
                            PantryView()
                        } label: {
                            Label("Pantry", systemImage: "basket")
                                .frame(maxWidth: .infinity)
                        }
                        Button {
                            editing = CustomRecipe()
                        } label: {
                            Label("Add", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Meals")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        confirmNewPlan = true
                    } label: {
                        Label("New plan", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
            }
            .confirmationDialog("Make a new meal plan for this week?", isPresented: $confirmNewPlan, titleVisibility: .visible) {
                if store.hasPickedMeals {
                    Button("Keep the meals I picked") { store.rebuildMealPlan(keepingPicks: true) }
                    Button("Replace everything") { store.rebuildMealPlan(keepingPicks: false) }
                } else {
                    Button("New meal plan") { store.rebuildMealPlan(keepingPicks: false) }
                }
            } message: {
                Text("Your grocery check-offs for this week start over.")
            }
            .sheet(item: $switching) { meal in
                MealOptionsView(mealId: meal.id)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingFilters) {
            RecipeFilterView()
                .environmentObject(store)
        }
        .sheet(item: $editing) { recipe in
                RecipeEditorView(recipe: recipe)
                    .environmentObject(store)
            }
            .onAppear {
                store.ensureMealPlan()
                selectedDay = store.todayPlanIndex ?? 0
                openLaunchSheet()
            }
        }
    }

    /// Opens a sheet right away for the CI screenshots.
    private func openLaunchSheet() {
        guard switching == nil, editing == nil else { return }
        switch LaunchOptions.sheet {
        case "meal": switching = store.state.mealPlan?.meal(id: "d\(selectedDay)-dinner")
        case "recipe", "ingredients": editing = store.state.customRecipes.first
        default: break
        }
    }

    private var staleBanner: some View {
        Card {
            Label("Your targets, household or budget changed", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                .font(.subheadline.weight(.semibold))
            Text(store.hasPickedMeals
                 ? "Rebuild this week's plan so portions, servings and costs match. Meals you picked stay."
                 : "Rebuild this week's plan so portions, servings and costs match.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Update meal plan") { store.rebuildMealPlan(keepingPicks: true) }
                .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder private var dayMeals: some View {
        if let plan = store.state.mealPlan {
            let meals = plan.meals(onDay: selectedDay)
            let eaten = MealPlanner.dayNutrition(plan, day: selectedDay, db: store.foods)
            VStack(spacing: 10) {
                ForEach(meals) { meal in
                    MealCard(meal: meal) { switching = meal }
                }
                HStack {
                    Text("Day total")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Units.grouped(Int(eaten.kcal))) kcal · \(Int(eaten.protein)) g protein")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
        } else {
            ProgressView()
        }
    }

    private var weekSummary: some View {
        let cost = store.weeklyFoodCost
        let budget = store.state.household.weeklyBudget
        return Card {
            Eyebrow(text: "This week", color: .secondary)
            HStack {
                Text("Food cost")
                Spacer()
                Text("\(Units.money(cost))\(store.isWeeklyCostKnown ? "" : "+") of \(Units.moneyRounded(budget))")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(cost > budget ? Color.red : Color.primary)
            }
            ProgressView(value: min(cost, budget), total: max(budget, 1))
                .tint(cost > budget ? Color.red : Theme.accent)
            Text(cost > budget
                 ? "Over budget. Raise the budget, share fewer meals, or tap New plan for cheaper picks."
                 : "Cooking for \(store.state.household.peopleSummary.lowercased()). Leftover package contents (rice, oats, sauces) carry into next week.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !store.isWeeklyCostKnown {
                Text("Some of your recipes have no price yet, so the real cost is higher.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct TargetsCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let targets = store.targets
        let slots = NutritionEngine.slotTargets(targets, includeSnack: store.state.household.includeSnack)
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: "Daily target")
                    Text("\(Units.grouped(Int(targets.calories))) kcal")
                        .font(.largeTitle.weight(.bold))
                }
                Spacer()
                TagChip(text: store.state.profile.goal.title)
            }
            HStack {
                MacroStat(value: "\(Int(targets.protein)) g", label: "protein", color: Theme.protein)
                MacroStat(value: "\(Int(targets.carbs)) g", label: "carbs", color: Theme.carbs)
                MacroStat(value: "\(Int(targets.fat)) g", label: "fat", color: Theme.fat)
            }
            Text(explanation(targets))
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            HStack(alignment: .top) {
                ForEach(MealSlot.allCases.filter { slots[$0] != nil }) { slot in
                    if let target = slots[slot] {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(slot.title).font(.caption.weight(.semibold))
                            Text("\(Int(target.calories)) kcal").font(.caption2).foregroundStyle(.secondary)
                            Text("\(Int(target.protein)) g P").font(.caption2).foregroundStyle(Theme.protein)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func explanation(_ targets: NutritionTargets) -> String {
        let maintenance = Units.grouped(Int((targets.tdee / 10).rounded() * 10))
        let change = Units.displayWeight(abs(targets.weeklyChangeKg), store.units)
        let rate = Units.formatNumber(change, maxFractionDigits: 1)
        switch store.state.profile.goal {
        case .cut:
            return "Maintenance is about \(maintenance) kcal. This deficit loses roughly \(rate) \(store.units.weightUnit) a week; protein stays high to keep your muscle."
        case .maintain:
            return "Maintenance is about \(maintenance) kcal. Steady weight while your lifts climb."
        case .bulk:
            return "Maintenance is about \(maintenance) kcal. This small surplus gains roughly \(rate) \(store.units.weightUnit) a week, mostly muscle with steady training."
        }
    }
}

private struct DayPicker: View {
    @EnvironmentObject private var store: AppStore
    @Binding var selected: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { day in
                let date = store.planDate(day: day)
                let isToday = Calendar.current.isDateInToday(date)
                Button {
                    selected = day
                } label: {
                    VStack(spacing: 2) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated)))
                            .font(.caption2.weight(.semibold))
                        Text(date.formatted(.dateTime.day()))
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(selected == day ? Theme.accent : Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(selected == day ? Color.white : (isToday ? Theme.accent : Color.primary))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Tap the meal for its recipe, or the round button to switch it.
struct MealCard: View {
    @EnvironmentObject private var store: AppStore
    let meal: PlannedMeal
    let onSwitch: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            NavigationLink {
                RecipeDetailView(recipeId: meal.recipeId, mealId: meal.id)
            } label: {
                details
            }
            .buttonStyle(.plain)
            SwitchButton(label: "Switch \(meal.slot.title.lowercased())", action: onSwitch)
        }
        .padding(.vertical, 14)
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var details: some View {
        let recipe = store.foods.recipe(meal.recipeId)
        let nutrition = store.foods.nutrition(ofRecipeId: meal.recipeId).scaled(meal.userServings)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: meal.slot.symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(meal.slot.title.uppercased())
                    if meal.isPicked {
                        Image(systemName: "pin.fill")
                            .accessibilityLabel("Your pick")
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                Text(recipe?.name ?? "Recipe")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Text("You: \(ServingsText.text(meal.userServings)) · \(Int(nutrition.kcal)) kcal · \(Int(nutrition.protein)) g protein")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if meal.isLeftovers {
                    Label("Leftovers from last night: nothing to cook", systemImage: "arrow.uturn.backward.circle")
                        .font(.caption)
                        .foregroundStyle(Theme.recovery)
                } else if meal.householdServings > 0 {
                    Text("Cooks \(ServingsText.text(cookServings)) for everyone · \(store.costText(store.mealCost(meal), for: recipe))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(store.costText(store.mealCost(meal), for: recipe))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var cookServings: Double {
        var total = meal.totalServings
        if let plan = store.state.mealPlan, let lunch = plan.leftoverLunch(after: meal) {
            total += lunch.totalServings
        }
        return total
    }
}

struct RecipeBrowser: View {
    @EnvironmentObject private var store: AppStore
    @State private var editing: CustomRecipe?
    @State private var recipeToAdd: Recipe?
    @State private var search = ""
    @State private var sortOption: RecipeSortOption = .recommended
    @State private var showingFilters = false

    private enum RecipeSortOption: String, CaseIterable, Identifiable {
        case recommended, calories, caloriesHigh, protein, price, cookTime
        var id: String { rawValue }
        var title: String {
            switch self {
            case .recommended: return "Recommended"
            case .calories: return "Lowest calories"
            case .caloriesHigh: return "Highest calories"
            case .protein: return "Highest protein"
            case .price: return "Lowest price"
            case .cookTime: return "Fastest to cook"
            }
        }
        var symbol: String {
            switch self {
            case .recommended: return "sparkles"
            case .calories: return "flame"
            case .caloriesHigh: return "flame.fill"
            case .protein: return "dumbbell"
            case .price: return "dollarsign"
            case .cookTime: return "clock"
            }
        }
    }

    private func sorted(_ recipes: [Recipe]) -> [Recipe] {
        switch sortOption {
        case .recommended:
            return recipes.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .calories:
            return recipes.sorted { store.foods.nutrition(of: $0).kcal < store.foods.nutrition(of: $1).kcal }
        case .caloriesHigh:
            return recipes.sorted { store.foods.nutrition(of: $0).kcal > store.foods.nutrition(of: $1).kcal }
        case .protein:
            return recipes.sorted { store.foods.nutrition(of: $0).protein > store.foods.nutrition(of: $1).protein }
        case .price:
            return recipes.sorted {
                store.foods.costPerServing(of: $0, overrides: store.state.priceOverrides)
                < store.foods.costPerServing(of: $1, overrides: store.state.priceOverrides)
            }
        case .cookTime:
            return recipes.sorted { $0.minutes < $1.minutes }
        }
    }

    private func matches(_ recipe: Recipe) -> Bool {
        guard passesDietaryFilters(recipe) else { return false }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return true }
        let ingredients = recipe.items.compactMap { store.foods.ingredient($0.id)?.name }
        let searchable = ([recipe.name] + recipe.tags + ingredients).joined(separator: " ").lowercased()
        return query.split(separator: " ").allSatisfy { searchable.contains($0) }
    }

    private func passesDietaryFilters(_ recipe: Recipe) -> Bool {
        let excluded = store.state.excludedIngredientIds
        for item in recipe.items {
            guard let ingredient = store.foods.ingredient(item.id) else { continue }
            if excluded.contains(ingredient.id) { return false }
            let name = ingredient.name.lowercased()
            let meatWords = ["beef", "pork", "chicken", "turkey", "bacon", "ham", "sausage", "fish", "salmon", "tuna", "shrimp", "crab", "anchovy", "gelatin"]
            let dairyAndEggWords = ["milk", "cheese", "yogurt", "butter", "cream", "whey", "casein", "egg", "honey", "gelatin"]
            let containsMeat = ingredient.aisle == .meat || meatWords.contains { name.contains($0) }
            let containsAnimalProduct = containsMeat || ingredient.aisle == .dairy ||
                dairyAndEggWords.contains { name.contains($0) }
            switch store.state.dietaryPreference {
            case .anything: break
            case .vegetarian:
                if containsMeat { return false }
            case .vegan:
                if containsAnimalProduct { return false }
            }
        }
        return true
    }

    var body: some View {
        List {
            yourRecipes
            ForEach(MealSlot.allCases) { slot in
                let recipes = sorted(store.foods.recipes(for: slot).filter(matches))
                if !recipes.isEmpty {
                    Section(slot.title) {
                        ForEach(recipes) { recipe in
                            let nutrition = store.foods.nutrition(of: recipe)
                            HStack(spacing: 10) {
                                NavigationLink {
                                    RecipeDetailView(recipeId: recipe.id, mealId: nil)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(recipe.name)
                                        Text("\(Int(nutrition.kcal)) kcal · \(Int(nutrition.protein)) g protein · \(Units.money(store.foods.costPerServing(of: recipe, overrides: store.state.priceOverrides)))/serving · \(recipe.minutes) min")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                Spacer(minLength: 0)
                                Button {
                                    recipeToAdd = recipe
                                } label: {
                                    Image(systemName: "calendar.badge.plus")
                                        .font(.title3)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Add \(recipe.name) to this week")
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Search meals, ingredients, or tags")
        .navigationTitle("Recipes")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Sort recipes", selection: $sortOption) {
                        ForEach(RecipeSortOption.allCases) { option in
                            Label(option.title, systemImage: option.symbol).tag(option)
                        }
                    }
                    Divider()
                    Button {
                        showingFilters = true
                    } label: {
                        Label("Diet & ingredient filters", systemImage: "line.3.horizontal.decrease.circle")
                    }
                } label: {
                    Label("Sort & Filter", systemImage: "slider.horizontal.3")
                }
            }
        }
        .sheet(item: $editing) { recipe in
            RecipeEditorView(recipe: recipe)
                .environmentObject(store)
        }
        .sheet(item: $recipeToAdd) { recipe in
            AddRecipeToWeekView(recipe: recipe)
                .environmentObject(store)
        }
    }

    private var yourRecipes: some View {
        Section("Your recipes") {
            ForEach(sorted(store.foods.recipes.filter { $0.isCustom && matches($0) })) { recipe in
                NavigationLink {
                    RecipeDetailView(recipeId: recipe.id, mealId: nil)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recipe.name)
                        Text(recipe.slots.map { $0.title }.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Button {
                editing = CustomRecipe()
            } label: {
                Label("Add your own recipe", systemImage: "plus.circle.fill")
            }
        }
    }
}


private struct AddRecipeToWeekView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let recipe: Recipe
    @State private var day = 0
    @State private var slot: MealSlot = .dinner

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(recipe.name).font(.headline)
                    Text("\(recipe.minutes) min · \(Int(store.foods.nutrition(of: recipe).protein)) g protein per serving")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Add to your week") {
                    Picker("Day", selection: $day) {
                        ForEach(0..<7, id: \.self) { index in
                            Text(store.planDate(day: index).formatted(.dateTime.weekday(.wide))).tag(index)
                        }
                    }
                    Picker("Meal", selection: $slot) {
                        ForEach(MealSlot.allCases.filter { $0 != .snack || store.state.household.includeSnack }) { mealSlot in
                            Text(mealSlot.title).tag(mealSlot)
                        }
                    }
                }
                Section {
                    Text("This replaces the meal already in that day and slot. Your other planned meals stay unchanged.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add to week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        store.addRecipeToWeek(recipe.id, day: day, slot: slot)
                        dismiss()
                    }
                }
            }
        }
    }
}


private struct RecipeFilterView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var ingredientSearch = ""

    private var ingredients: [Ingredient] {
        store.foods.ingredients
            .filter { ingredientSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(ingredientSearch) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Dietary preference") {
                    Picker("Show recipes for", selection: $store.state.dietaryPreference) {
                        ForEach(DietaryPreference.allCases) { preference in
                            Text(preference.title).tag(preference)
                        }
                    }
                    Text("Vegan excludes meat, fish, dairy, eggs and common animal-derived ingredients. Vegetarian excludes meat and fish.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    TextField("Find an ingredient or allergen", text: $ingredientSearch)
                    if !store.state.excludedIngredientIds.isEmpty {
                        Button("Clear excluded ingredients", role: .destructive) {
                            store.state.excludedIngredientIds = []
                        }
                    }
                    ForEach(ingredients) { ingredient in
                        Toggle(isOn: Binding(
                            get: { store.state.excludedIngredientIds.contains(ingredient.id) },
                            set: { excluded in
                                if excluded {
                                    store.state.excludedIngredientIds.insert(ingredient.id)
                                } else {
                                    store.state.excludedIngredientIds.remove(ingredient.id)
                                }
                            }
                        )) {
                            Text(ingredient.name)
                        }
                    }
                } header: {
                    Text("Exclude ingredients")
                } footer: {
                    Text("Recipes containing any selected ingredient are hidden. Check product labels and cross-contact information yourself; this filter cannot guarantee allergy safety.")
                }
            }
            .navigationTitle("Recipe filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
