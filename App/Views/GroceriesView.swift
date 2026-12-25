import SwiftUI

struct GroceriesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var confirmReset = false
    @State private var showWalmartShop = false

    var body: some View {
        let list = store.shoppingList
        NavigationStack {
            List {
                Section {
                    BudgetSummary(list: list)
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
                    Button {
                        showWalmartShop = true
                    } label: {
                        Label("Shop Walmart", systemImage: "cart")
                    }
                    .disabled(walmartItems.isEmpty)
                }
                ToolbarItem(placement: .secondaryAction) {
                    ShareLink(item: list.plainText(system: store.units, have: store.state.shoppingHave,
                                                   neededStaples: store.state.stapleNeeds)) {
                        Label("Share list", systemImage: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Uncheck everything") { confirmReset = true }
                }
            }
            .sheet(isPresented: $showWalmartShop) {
                WalmartShoppingView(
                    title: "Weekly meal plan",
                    items: walmartItems,
                    footer: "These are product-search links, not a direct Walmart cart import. Confirm the product, package size, local price and availability on Walmart before adding it to your cart."
                )
            }
            .confirmationDialog("Uncheck every item?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Uncheck everything", role: .destructive) {
                    store.state.shoppingChecked = []
                }
            }
            .onAppear { store.ensureMealPlan() }
        }
    }

    private var walmartItems: [WalmartShoppingItem] {
        store.shoppingList.items.compactMap { item in
            let isNeeded = item.isStaple
                ? store.state.stapleNeeds.contains(item.id)
                : !store.state.shoppingHave.contains(item.id)
            guard isNeeded, !store.state.shoppingChecked.contains(item.id) else { return nil }
            return WalmartShoppingItem(
                id: item.id,
                name: item.ingredient.name,
                quantity: ShoppingListBuilder.purchaseText(item, system: store.units),
                estimatedPrice: Units.money(item.checkoutCost)
            )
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
            Text(have ? "Have it" : Units.money(item.checkoutCost))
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
                Text(needed ? "Buying: \(item.packs) × \(item.ingredient.packLabel)" : "Using \(QuantityFormatter.shoppingAmount(item.amount, of: item.ingredient, system: store.units))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if needed {
                Text(Units.money(item.checkoutCost))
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
