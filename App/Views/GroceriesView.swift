import SwiftUI

struct GroceriesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var confirmReset = false


    private func shareText(for list: ShoppingList) -> String {
        let base = list.plainText(system: store.units, have: store.state.shoppingHave,
                                  neededStaples: store.state.stapleNeeds)
        let restock = store.pantryRestockCandidates
        guard !restock.isEmpty else { return base }
        let lines = restock.map { item in
            "- \(item.name): \(Units.formatNumber(item.quantity, maxFractionDigits: 2)) \(item.unit) left"
        }
        return base + "\n\nPANTRY RESTOCK\n" + lines.joined(separator: "\n")
    }

    var body: some View {
        let list = store.shoppingList
        NavigationStack {
            List {
                Section {
                    BudgetSummary(list: list)
                    Button {
                        store.markAllPurchased()
                        Haptics.tap()
                    } label: {
                        Label("Mark remaining items purchased & add to pantry", systemImage: "basket.fill")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.remainingGroceryCount == 0)
                }
                ForEach(Aisle.allCases.filter { $0 != .staples }) { aisle in
                    let items = list.items(in: aisle)
                    if !items.isEmpty {
                        Section {
                            ForEach(items) { item in
                                GroceryRow(item: item)
                            }
                        } header: {
                            Label(aisle.title, systemImage: aisle.symbol)
                        }
                    }
                }
                let staples = list.items(in: .staples)
                if !staples.isEmpty {
                    Section {
                        ForEach(staples) { item in
                            StapleRow(item: item)
                        }
                    } header: {
                        Label(Aisle.staples.title, systemImage: Aisle.staples.symbol)
                    } footer: {
                        Text("Assumed to be in your kitchen. Tap one you're out of to add it to the list and the total.")
                    }
                }
                if !store.pantryRestockCandidates.isEmpty {
                    Section {
                        ForEach(store.pantryRestockCandidates) { item in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.headline)
                                    Text("\(Units.formatNumber(item.quantity, maxFractionDigits: 2)) \(item.unit) left · about \(Int(ceil(item.estimatedDaysRemaining ?? 0))) days remaining")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Restocked") { store.markPantryRestocked(item.id) }
                                    .buttonStyle(.bordered)
                            }
                        }
                    } header: {
                        Label("Pantry restock", systemImage: "shippingbox")
                    } footer: {
                        Text("Items appear here automatically when your estimated supply drops to seven days or less. Mark one restocked after buying it; scan again to update a new expiration date.")
                    }
                }
                Section {
                    Text(store.foods.pricesNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    NavigationLink("Edit grocery prices") { PricesView() }
                }
            }
            .navigationTitle("Groceries")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: shareText(for: list)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Uncheck everything") { confirmReset = true }
                }
            }
            .confirmationDialog("Uncheck every item?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Uncheck everything", role: .destructive) {
                    store.state.shoppingChecked = []
                }
            }
            .onAppear { store.ensureMealPlan() }
        }
    }
}

private struct BudgetSummary: View {
    @EnvironmentObject private var store: AppStore
    let list: ShoppingList

    var body: some View {
        let used = list.usedCost
        let budget = store.state.household.weeklyBudget
        let checkout = list.checkoutCost(have: store.state.shoppingHave, neededStaples: store.state.stapleNeeds)
        let leftover = list.leftoverValue(have: store.state.shoppingHave, neededStaples: store.state.stapleNeeds)
        let unpriced = list.items.filter { !$0.isPriced && !$0.isStaple && !store.state.shoppingHave.contains($0.id) }.count
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Meals this week").font(.subheadline)
                Spacer()
                Text("\(Units.money(used)) / \(Units.moneyRounded(budget))")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(used > budget ? Color.red : Color.primary)
            }
            ProgressView(value: min(used, budget), total: max(budget, 1))
                .tint(used > budget ? Color.red : Theme.accent)
            Text(used > budget
                 ? "Over budget by \(Units.money(used - budget)). Try New plan on the Meals tab or raise your budget."
                 : "Under budget by \(Units.money(budget - used)).")
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text("Estimated checkout").font(.subheadline)
                Spacer()
                Text(Units.money(checkout)).font(.headline.monospacedDigit())
            }
            Text("About \(Units.moneyRounded(leftover)) of that is extra in whole bags, jars and tubs that carries into next week. Swipe left on anything you already have to drop it from the total.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if unpriced > 0 {
                Text("Not counting \(unpriced) item\(unpriced == 1 ? "" : "s") without a price. Add one under Edit grocery prices.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct GroceryRow: View {
    @EnvironmentObject private var store: AppStore
    let item: ShoppingItem

    var body: some View {
        let checked = store.state.shoppingChecked.contains(item.id)
        let have = store.state.shoppingHave.contains(item.id)
        HStack(spacing: 12) {
            Button {
                store.toggleChecked(item.id)
                Haptics.tap()
            } label: {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checked ? Theme.accent : Color.secondary)
            }
            .buttonStyle(.borderless)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.ingredient.name)
                    .strikethrough(checked || have)
                    .foregroundStyle(have || checked ? Color.secondary : Color.primary)
                Text(ShoppingListBuilder.purchaseText(item, system: store.units))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(have ? "Have it" : (item.isPriced ? Units.money(item.checkoutCost) : "No price"))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .swipeActions(edge: .trailing) {
            Button {
                store.toggleHave(item.id)
            } label: {
                Label(have ? "Need it" : "Have it", systemImage: have ? "cart.badge.plus" : "house.fill")
            }
            .tint(have ? Color.blue : Theme.recovery)
        }
    }
}

private struct StapleRow: View {
    @EnvironmentObject private var store: AppStore
    let item: ShoppingItem

    var body: some View {
        let needed = store.state.stapleNeeds.contains(item.id)
        let checked = store.state.shoppingChecked.contains(item.id)
        HStack(spacing: 12) {
            Button {
                if needed {
                    store.toggleChecked(item.id)
                } else {
                    store.toggleStapleNeed(item.id)
                }
                Haptics.tap()
            } label: {
                Image(systemName: needed ? (checked ? "checkmark.circle.fill" : "circle") : "house")
                    .font(.title3)
                    .foregroundStyle(needed ? Theme.accent : Color.secondary)
            }
            .buttonStyle(.borderless)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.ingredient.name)
                    .strikethrough(checked)
                Text(needed && item.isPriced ? "Buying: \(item.packs) × \(item.ingredient.packLabel)" : "Using \(QuantityFormatter.shoppingAmount(item.amount, of: item.ingredient, system: store.units))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if needed {
                Text(item.isPriced ? Units.money(item.checkoutCost) : "No price")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .swipeActions(edge: .trailing) {
            Button {
                store.toggleStapleNeed(item.id)
            } label: {
                Label(needed ? "Have it" : "Need it", systemImage: needed ? "house.fill" : "cart.badge.plus")
            }
            .tint(needed ? Theme.recovery : Color.blue)
        }
    }
}
