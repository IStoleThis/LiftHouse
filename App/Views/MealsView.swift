import SwiftUI

struct MealsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selectedDay = 0
    @State private var confirmNewPlan = false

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
                    NavigationLink {
                        RecipeBrowser()
                    } label: {
                        Label("Browse all recipes", systemImage: "book.fill")
                            .frame(maxWidth: .infinity)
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
                Button("New meal plan") { store.rebuildMealPlan() }
            } message: {
                Text("Your swaps and grocery check-offs for this week will be replaced.")
            }
            .onAppear {
                store.ensureMealPlan()
                selectedDay = store.todayPlanIndex ?? 0
            }
        }
    }

    private var staleBanner: some View {
        Card {
            Label("Your targets, household or budget changed", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                .font(.subheadline.weight(.semibold))
            Text("Rebuild this week's plan so portions, servings and costs match.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Update meal plan") { store.rebuildMealPlan() }
                .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder private var dayMeals: some View {
        if let plan = store.state.mealPlan {
            let meals = plan.meals(onDay: selectedDay)
            let eaten = MealPlanner.dayNutrition(plan, day: selectedDay, db: store.foods)
            VStack(spacing: 10) {
                ForEach(meals) { meal in
                    NavigationLink {
                        RecipeDetailView(recipeId: meal.recipeId, mealId: meal.id)
                    } label: {
                        MealCard(meal: meal)
                    }
                    .buttonStyle(.plain)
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
                Text("\(Units.money(cost)) of \(Units.moneyRounded(budget))")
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

struct MealCard: View {
    @EnvironmentObject private var store: AppStore
    let meal: PlannedMeal

    var body: some View {
        let recipe = store.foods.recipe(meal.recipeId)
        let nutrition = store.foods.nutrition(ofRecipeId: meal.recipeId).scaled(meal.userServings)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: meal.slot.symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(meal.slot.title.uppercased())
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
                    Text("Cooks \(ServingsText.text(cookServings)) for everyone · \(Units.money(store.mealCost(meal)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(Units.money(store.mealCost(meal)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

enum RecipeSortOption: String, CaseIterable, Identifiable {
    case price = "Price"
    case time = "Prep time"
    case calories = "Calories"
    case protein = "Protein"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .price: return "dollarsign.circle"
        case .time: return "clock"
        case .calories: return "flame"
        case .protein: return "figure.strengthtraining.traditional"
        }
    }
}

struct RecipeBrowser: View {
    @EnvironmentObject private var store: AppStore
    @State private var sortOption: RecipeSortOption = .price
    @State private var ascending = true

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Menu {
                        Picker("Sort recipes by", selection: $sortOption) {
                            ForEach(RecipeSortOption.allCases) { option in
                                Label(option.rawValue, systemImage: option.symbol).tag(option)
                            }
                        }
                    } label: {
                        Label("Sort: \\(sortOption.rawValue)", systemImage: sortOption.symbol)
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityLabel("Sort recipes by \\(sortOption.rawValue)")

                    Spacer()

                    Button {
                        ascending.toggle()
                    } label: {
                        Label(ascending ? "Lowest first" : "Highest first",
                              systemImage: ascending ? "arrow.up" : "arrow.down")
                            .font(.subheadline)
                    }
                    .accessibilityLabel(ascending ? "Sort lowest to highest" : "Sort highest to lowest")
                }
                .padding(.vertical, 4)
            }

            ForEach(MealSlot.allCases) { slot in
                Section(slot.title) {
                    ForEach(sortedRecipes(store.foods.recipes(for: slot))) { recipe in
                        let nutrition = store.foods.nutrition(of: recipe)
                        NavigationLink {
                            RecipeDetailView(recipeId: recipe.id, mealId: nil)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(recipe.name)
                                Text("\\(Int(nutrition.kcal)) kcal · \\(Int(nutrition.protein)) g protein · \\(Units.money(store.foods.costPerServing(of: recipe, overrides: store.state.priceOverrides)))/serving · \\(recipe.minutes) min")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Recipes")
    }

    private func sortedRecipes(_ recipes: [Recipe]) -> [Recipe] {
        recipes.sorted { lhs, rhs in
            let left: Double
            let right: Double
            switch sortOption {
            case .price:
                left = store.foods.costPerServing(of: lhs, overrides: store.state.priceOverrides)
                right = store.foods.costPerServing(of: rhs, overrides: store.state.priceOverrides)
            case .time:
                left = Double(lhs.minutes)
                right = Double(rhs.minutes)
            case .calories:
                left = store.foods.nutrition(of: lhs).kcal
                right = store.foods.nutrition(of: rhs).kcal
            case .protein:
                left = store.foods.nutrition(of: lhs).protein
                right = store.foods.nutrition(of: rhs).protein
            }
            if left == right { return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending }
            return ascending ? left < right : left > right
        }
    }
}
