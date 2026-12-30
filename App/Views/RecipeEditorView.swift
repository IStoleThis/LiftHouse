import SwiftUI

/// Add or edit one of your own recipes.
struct RecipeEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private let original: CustomRecipe
    private let onSaved: (CustomRecipe) -> Void
    @State private var draft: CustomRecipe
    @State private var steps: String
    @State private var picker: PickerStart?
    @State private var confirmDiscard = false
    @FocusState private var isNaming: Bool

    init(recipe: CustomRecipe, onSaved: @escaping (CustomRecipe) -> Void = { _ in }) {
        original = recipe
        self.onSaved = onSaved
        _draft = State(initialValue: recipe)
        _steps = State(initialValue: recipe.steps.joined(separator: "\n"))
    }

    /// The draft with the steps field turned into steps.
    private var recipe: CustomRecipe {
        var recipe = draft
        recipe.steps = CustomRecipe.steps(from: steps)
        return recipe
    }

    private var hasChanges: Bool { recipe != original }

    var body: some View {
        NavigationStack {
            Form {
                basicsSection
                ingredientsSection
                stepsSection
                nutritionSection
                extrasSection
                if let problem = recipe.problem {
                    Section {
                        Label(problem, systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(store.customRecipe(original.id) == nil ? "New recipe" : "Edit recipe")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .keyboardDoneButton(isShown: !isNaming)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { confirmDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(recipe.problem != nil)
                }
            }
            .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .sheet(item: $picker) { start in
                IngredientPicker(draft: $draft, startingAt: start.ingredientId)
                    .environmentObject(store)
            }
            .onAppear {
                if LaunchOptions.sheet == "ingredients" && picker == nil { picker = PickerStart(ingredientId: nil) }
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private func save() {
        let finished = recipe
        store.saveRecipe(finished)
        Haptics.success()
        onSaved(finished)
        dismiss()
    }

    // MARK: Sections

    private var basicsSection: some View {
        Section {
            TextField("Recipe name", text: $draft.name)
                .focused($isNaming)
                .submitLabel(.done)
            VStack(alignment: .leading, spacing: 8) {
                Text("Good for")
                HStack(spacing: 6) {
                    ForEach(MealSlot.allCases) { slot in
                        ToggleChip(title: slot.title, isOn: fits(slot))
                    }
                }
            }
            .padding(.vertical, 4)
            Stepper("Makes \(draft.servings) serving\(draft.servings == 1 ? "" : "s")", value: $draft.servings,
                    in: CustomRecipe.servingsRange)
            Stepper("Takes \(draft.minutes) min", value: $draft.minutes, in: 0...480, step: 5)
        }
    }

    private var ingredientsSection: some View {
        Section {
            ForEach(draft.items) { item in
                Button {
                    picker = PickerStart(ingredientId: item.ingredientId)
                } label: {
                    itemRow(item)
                }
            }
            .onDelete { draft.items.remove(atOffsets: $0) }
            Button {
                picker = PickerStart(ingredientId: nil)
            } label: {
                Label("Add ingredients", systemImage: "plus.circle.fill")
            }
        } header: {
            Text("Ingredients")
        } footer: {
            Text("Amounts for the whole recipe. LiftHouse scales them to your household and puts them on the grocery list.")
        }
    }

    private func itemRow(_ item: CustomRecipeItem) -> some View {
        let ingredient = store.foods.ingredient(item.ingredientId)
        return HStack {
            Text(ingredient?.name ?? "Ingredient")
                .foregroundStyle(Color.primary)
            Spacer()
            Text(item.unit.text(item.amount, of: ingredient))
                .foregroundStyle(Color.secondary)
        }
    }

    private var stepsSection: some View {
        Section {
            TextField("One step per line", text: $steps, axis: .vertical)
                .lineLimit(4...)
        } header: {
            Text("Steps (optional)")
        } footer: {
            Text("Type or paste them, one per line. Numbering and bullets are cleaned up for you.")
        }
    }

    private var nutritionSection: some View {
        let built = draft.recipe { store.foods.ingredient($0) }
        let unmeasured = draft.entersNutrition ? [] : store.foods.withoutNutrition(in: built)
        return Section {
            Picker("Nutrition", selection: entersNutrition) {
                Text("From ingredients").tag(false)
                Text("I'll enter it").tag(true)
            }
            .pickerStyle(.segmented)
            if draft.entersNutrition {
                NumberField(title: "Calories", value: $draft.kcal, unit: "kcal")
                NumberField(title: "Protein", value: $draft.protein, fractionDigits: 1, unit: "g")
                NumberField(title: "Carbs", value: $draft.carbs, fractionDigits: 1, unit: "g")
                NumberField(title: "Fat", value: $draft.fat, fractionDigits: 1, unit: "g")
            } else {
                let total = store.foods.nutrition(ofDraft: draft)
                HStack {
                    MacroStat(value: "\(Int(total.kcal))", label: "kcal")
                    MacroStat(value: "\(Int(total.protein)) g", label: "protein", color: Theme.protein)
                    MacroStat(value: "\(Int(total.carbs)) g", label: "carbs", color: Theme.carbs)
                    MacroStat(value: "\(Int(total.fat)) g", label: "fat", color: Theme.fat)
                }
            }
        } header: {
            Text("Nutrition per serving")
        } footer: {
            if !unmeasured.isEmpty {
                Text("Leaves out \(unmeasured.map { $0.name.lowercased() }.joined(separator: ", ")). Tap it above to add its nutrition, or enter the totals yourself.")
            }
        }
    }

    private var extrasSection: some View {
        Section {
            Toggle("Use in new meal plans", isOn: $draft.autoPlan)
            TextField("Notes (optional)", text: $draft.note, axis: .vertical)
        } footer: {
            Text("When it's off, the recipe is only planned when you switch a meal to it.")
        }
    }

    // MARK: Bindings

    private func fits(_ slot: MealSlot) -> Binding<Bool> {
        Binding(
            get: { draft.slots.contains(slot) },
            set: { isOn in
                Keyboard.dismiss()
                if isOn {
                    draft.slots.append(slot)
                } else {
                    draft.slots.removeAll { $0 == slot }
                }
            }
        )
    }

    /// Starts your own numbers from what the ingredients add up to.
    private var entersNutrition: Binding<Bool> {
        Binding(
            get: { draft.entersNutrition },
            set: { isOn in
                if isOn && draft.enteredNutrition == Nutrition() {
                    let total = store.foods.nutrition(ofDraft: draft)
                    draft.kcal = total.kcal.rounded()
                    draft.protein = total.protein.rounded()
                    draft.carbs = total.carbs.rounded()
                    draft.fat = total.fat.rounded()
                }
                draft.entersNutrition = isOn
            }
        )
    }
}

/// Opens the ingredient list, or one ingredient's amount.
private struct PickerStart: Identifiable {
    let id = UUID()
    let ingredientId: String?
}

/// Adds ingredients one after another: pick one, set the amount, pick the next.
private struct IngredientPicker: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Binding private var draft: CustomRecipe
    private let startedAt: String?
    @State private var path: [Page]
    @State private var search = ""
    /// Counts finished ingredients, so the search field closes after each one.
    @State private var finished = 0

    private enum Page: Hashable {
        case amount(String)
        case details(CustomIngredient)
    }

    init(draft: Binding<CustomRecipe>, startingAt ingredientId: String?) {
        _draft = draft
        startedAt = ingredientId
        _path = State(initialValue: ingredientId.map { [Page.amount($0)] } ?? [])
    }

    private var query: String { search.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                newIngredientSection
                section("Your ingredients", matches.filter { $0.isCustom })
                ForEach(Aisle.allCases) { aisle in
                    section(aisle.title, matches.filter { !$0.isCustom && $0.aisle == aisle })
                }
            }
            .background(SearchCloser(trigger: finished))
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Chicken, rice, onion…")
            .navigationTitle("Add ingredients")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .amount(let id): amountPage(id)
                case .details(let ingredient):
                    IngredientEditor(ingredient: ingredient) { saved in path = [.amount(saved.id)] }
                }
            }
        }
    }

    private var matches: [Ingredient] {
        let words = query.lowercased().split(separator: " ")
        return store.foods.ingredients.filter { ingredient in
            let name = ingredient.name.lowercased()
            return words.allSatisfy { name.contains($0) }
        }
    }

    private var newIngredientSection: some View {
        Section {
            Button {
                path.append(.details(.new(named: query, system: store.units)))
            } label: {
                Label(query.isEmpty ? "Something that isn't listed" : "Add \u{201C}\(query)\u{201D} as a new ingredient",
                      systemImage: "plus.circle.fill")
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ ingredients: [Ingredient]) -> some View {
        if !ingredients.isEmpty {
            Section(title) {
                ForEach(ingredients) { ingredient in
                    row(ingredient)
                }
            }
        }
    }

    private func row(_ ingredient: Ingredient) -> some View {
        let item = draft.items.first { $0.ingredientId == ingredient.id }
        let isUsed = item != nil || !store.recipes(using: ingredient.id).isEmpty
        return Button {
            path.append(.amount(ingredient.id))
        } label: {
            HStack {
                Text(ingredient.name)
                    .foregroundStyle(Color.primary)
                Spacer()
                if let item = item {
                    Text(item.unit.text(item.amount, of: ingredient))
                        .foregroundStyle(Color.secondary)
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .swipeActions {
            if let mine = store.customIngredient(ingredient.id) {
                if !isUsed {
                    Button(role: .destructive) {
                        store.deleteIngredient(mine.id)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                Button {
                    path.append(.details(mine))
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .tint(Theme.accent)
            }
        }
    }

    @ViewBuilder private func amountPage(_ id: String) -> some View {
        if let ingredient = store.foods.ingredient(id) {
            let mine = store.customIngredient(id)
            AmountEditor(ingredient: ingredient, item: draft.items.first { $0.ingredientId == id }, servings: draft.servings,
                         system: store.units, onEditDetails: mine.map { mine in { path.append(.details(mine)) } },
                         onRemove: { finish { draft.items.removeAll { $0.ingredientId == id } } }) { amount, unit in
                finish {
                    if let index = draft.items.firstIndex(where: { $0.ingredientId == id }) {
                        draft.items[index].amount = amount
                        draft.items[index].unit = unit
                    } else {
                        draft.items.append(CustomRecipeItem(ingredientId: id, amount: amount, unit: unit))
                    }
                }
            }
        }
    }

    /// Changes the recipe, then goes back to where you came from.
    private func finish(_ change: () -> Void) {
        change()
        Haptics.tap()
        if startedAt == nil {
            // The list, ready for the next one.
            search = ""
            path = []
            finished += 1
        } else {
            dismiss()
        }
    }
}

/// Closes an open search field when `trigger` changes. While it's open it hides the toolbar, Done button included.
/// It has to sit inside the searchable view to reach the field.
private struct SearchCloser: View {
    @Environment(\.dismissSearch) private var dismissSearch
    let trigger: Int

    var body: some View {
        Color.clear
            .onChange(of: trigger) { _ in
                // Once the list has slid back into view.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { dismissSearch() }
            }
    }
}

/// How much of one ingredient goes into the whole recipe.
private struct AmountEditor: View {
    let ingredient: Ingredient
    let servings: Int
    let onEditDetails: (() -> Void)?
    let onRemove: () -> Void
    let onSave: (Double, AmountUnit) -> Void
    private let units: [AmountUnit]
    /// Fixed when the page opens, so nothing changes under your finger as it closes.
    @State private var isNew: Bool
    @State private var amount: Double
    @State private var unit: AmountUnit

    private static let fractions: [(text: String, value: Double)] = [
        ("¼", 0.25), ("⅓", 1.0 / 3), ("½", 0.5), ("⅔", 2.0 / 3), ("¾", 0.75)
    ]

    init(ingredient: Ingredient, item: CustomRecipeItem?, servings: Int, system: UnitSystem,
         onEditDetails: (() -> Void)?, onRemove: @escaping () -> Void, onSave: @escaping (Double, AmountUnit) -> Void) {
        self.ingredient = ingredient
        self.servings = servings
        self.onEditDetails = onEditDetails
        self.onRemove = onRemove
        self.onSave = onSave
        units = AmountUnit.options(for: ingredient, system: system)
        _isNew = State(initialValue: item == nil)
        _amount = State(initialValue: item?.amount ?? 0)
        _unit = State(initialValue: item?.unit ?? units.first ?? .count)
    }

    var body: some View {
        Form {
            Section {
                NumberField(title: "Amount", value: $amount, fractionDigits: 2, startsFocused: isNew)
                HStack(spacing: 6) {
                    ForEach(AmountEditor.fractions, id: \.text) { fraction in
                        Button(fraction.text) { amount = amount.rounded(.down) + fraction.value }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                    }
                }
                if units.count > 1 {
                    Picker("Unit", selection: $unit) {
                        ForEach(units) { unit in
                            Text(unit.label(of: ingredient)).tag(unit)
                        }
                    }
                }
            } header: {
                Text("For the whole recipe (\(servings) serving\(servings == 1 ? "" : "s"))")
            } footer: {
                Text(summary)
            }
            if let onEditDetails = onEditDetails {
                Section {
                    Button("Edit price & nutrition", action: onEditDetails)
                }
            }
            Section {
                Button {
                    onSave(amount, unit)
                } label: {
                    Text(isNew ? "Add to recipe" : "Update")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(amount <= 0)
            }
            .listRowBackground(Color.clear)
            if !isNew {
                Section {
                    Button("Remove from recipe", role: .destructive, action: onRemove)
                }
            }
        }
        .navigationTitle(ingredient.name)
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
    }

    private var summary: String {
        guard amount > 0, let quantity = unit.baseQuantity(CustomFood.clean(amount, max: 100_000), of: ingredient) else { return "" }
        let share = ingredient.nutrition(quantity: quantity / Double(max(servings, 1)))
        if ingredient.isCustom && share == Nutrition() { return "No nutrition info yet, so it counts as zero." }
        return "Adds \(Int(share.kcal)) kcal and \(Int(share.protein)) g protein to each serving."
    }
}

/// Name, price and nutrition for an ingredient that isn't in the bundled list.
private struct IngredientEditor: View {
    @EnvironmentObject private var store: AppStore
    @State private var draft: CustomIngredient
    private let onSaved: (CustomIngredient) -> Void

    init(ingredient: CustomIngredient, onSaved: @escaping (CustomIngredient) -> Void) {
        _draft = State(initialValue: ingredient)
        self.onSaved = onSaved
    }

    /// Recipes have amounts in ounces, cups or pieces of it, so that can't change under them.
    private var isUsed: Bool { !store.recipes(using: draft.id).isEmpty }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $draft.name)
                Picker("Aisle", selection: $draft.aisle) {
                    ForEach(Aisle.allCases) { aisle in
                        Text(aisle.title).tag(aisle)
                    }
                }
                Picker("Measured by", selection: measuredBy) {
                    Text("Weight").tag(MeasureUnit.g)
                    Text("Volume").tag(MeasureUnit.ml)
                    Text("Count").tag(MeasureUnit.piece)
                }
                .pickerStyle(.segmented)
                .disabled(isUsed)
            } footer: {
                Text(isUsed
                     ? "One of your recipes uses it, so how it's measured is fixed."
                     : "Weight for things like meat, volume for things you pour or spoon, count for things like avocados.")
            }
            Section {
                NumberField(title: "Price ($)", value: $draft.price, fractionDigits: 2)
                amountRow(draft.unit == .piece ? "Pieces per pack" : "Package size", $draft.packAmount, $draft.packUnit)
            } header: {
                Text("Price (optional)")
            } footer: {
                Text("What one package costs, so your budget and grocery list can count it.")
            }
            Section {
                amountRow("Serving size", $draft.labelAmount, $draft.labelUnit)
                NumberField(title: "Calories", value: $draft.kcal, fractionDigits: 1, unit: "kcal")
                NumberField(title: "Protein", value: $draft.protein, fractionDigits: 1, unit: "g")
                NumberField(title: "Carbs", value: $draft.carbs, fractionDigits: 1, unit: "g")
                NumberField(title: "Fat", value: $draft.fat, fractionDigits: 1, unit: "g")
            } header: {
                Text("Nutrition (optional)")
            } footer: {
                Text("Copy it from the label. Left blank, it counts as zero.")
            }
        }
        .navigationTitle(store.customIngredient(draft.id) == nil ? "New ingredient" : "Edit ingredient")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    store.saveIngredient(draft)
                    onSaved(draft)
                }
                .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var measuredBy: Binding<MeasureUnit> {
        Binding(get: { draft.unit }, set: { draft.measure(by: $0, system: store.units) })
    }

    private func amountRow(_ title: String, _ amount: Binding<Double>, _ unit: Binding<AmountUnit>) -> some View {
        let units = AmountUnit.options(base: draft.unit, system: store.units)
        return HStack {
            NumberField(title: title, value: amount, fractionDigits: 2)
            if units.count > 1 {
                Picker(title, selection: unit) {
                    ForEach(units) { unit in
                        Text(unit.label()).tag(unit)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
        }
    }
}
