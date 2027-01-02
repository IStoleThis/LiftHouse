import Charts
import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var store: AppStore
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.state.profile.name.isEmpty ? "You" : store.state.profile.name)
                                .font(.title3.weight(.semibold))
                            Text("\(store.state.profile.goal.title) · \(store.daysPerWeek) workouts a week · \(store.state.household.peopleSummary)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    NavigationLink {
                        WeightLogView()
                    } label: {
                        HStack {
                            Label("Body weight", systemImage: "scalemass.fill")
                            Spacer()
                            Text(Units.formatBodyWeight(store.state.profile.weightKg, store.units))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Training") {
                    Picker("Workout style", selection: $store.state.trainingMode) {
                        ForEach(TrainingMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Text(store.state.trainingMode.detail).font(.footnote).foregroundStyle(.secondary)
                }

                Section("Settings") {
                    NavigationLink {
                        EditorForm(title: "Body & goal") {
                            BodySection(profile: $store.state.profile, units: store.units)
                        }
                    } label: {
                        Label("Body & goal", systemImage: "figure.walk")
                    }
                    NavigationLink {
                        StrengthEditor()
                    } label: {
                        Label("Strength numbers", systemImage: "bolt.fill")
                    }
                    NavigationLink {
                        EditorForm(title: "Equipment") {
                            EquipmentSection(equipment: $store.state.equipment, units: store.units)
                        }
                    } label: {
                        Label("Equipment", systemImage: "dumbbell.fill")
                    }
                    NavigationLink {
                        EditorForm(title: "Schedule & reminders", onLeave: { store.scheduleChanged() }) {
                            ScheduleSection(schedule: $store.state.schedule)
                        }
                    } label: {
                        Label("Schedule & reminders", systemImage: "bell.fill")
                    }
                    NavigationLink {
                        EditorForm(title: "Household & budget") {
                            HouseholdSection(household: $store.state.household)
                            BudgetSection(household: $store.state.household)
                        }
                    } label: {
                        Label("Household & budget", systemImage: "house.fill")
                    }
                    NavigationLink {
                        PricesView()
                    } label: {
                        Label("Grocery prices", systemImage: "dollarsign.circle.fill")
                    }
                    NavigationLink {
                        ShareACartSettingsView()
                    } label: {
                        Label("Share-A-Cart", systemImage: "cart.badge.gearshape")
                    }
                }

                Section("Units") {
                    Picker("Units", selection: $store.state.units) {
                        ForEach(UnitSystem.allCases) { system in
                            Text(system.title).tag(system)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Text("LiftHouse gives general fitness and nutrition guidance, not medical advice. Check with a doctor before starting if you have a health condition, an injury, or are pregnant. Calorie targets are estimates: adjust if your weight isn't moving the way you want after 2-3 weeks.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("About")
                }

                Section {
                    Button("Reset everything", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("Me")
            .confirmationDialog("Erase all LiftHouse data?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Erase everything", role: .destructive) { store.resetAll() }
            } message: {
                Text("This deletes your profile, workout history and meal plans, and can't be undone.")
            }
        }
    }
}

/// A settings form that saves as you edit and refreshes reminders when you leave it.
struct EditorForm<Content: View>: View {
    @EnvironmentObject private var store: AppStore
    let title: String
    var onLeave: (() -> Void)?
    let content: Content

    init(title: String, onLeave: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.onLeave = onLeave
        self.content = content()
    }

    var body: some View {
        Form {
            content
        }
        .navigationTitle(title)
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
        .onDisappear {
            if let onLeave = onLeave {
                onLeave()
            } else {
                store.settingsChanged()
            }
        }
    }
}

struct WeightLogView: View {
    @EnvironmentObject private var store: AppStore
    @State private var newWeight: Double = 0

    private var entries: [WeightEntry] { store.state.weightLog.sorted { $0.date < $1.date } }

    var body: some View {
        Form {
            if entries.count >= 2 {
                Section("Trend") {
                    Chart(entries) { entry in
                        LineMark(x: .value("Date", entry.date),
                                 y: .value("Weight", Units.displayWeight(entry.kg, store.units)))
                            .foregroundStyle(Theme.accent)
                        PointMark(x: .value("Date", entry.date),
                                  y: .value("Weight", Units.displayWeight(entry.kg, store.units)))
                            .foregroundStyle(Theme.accent)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 200)
                    .padding(.vertical, 8)
                    if let first = entries.first, let last = entries.last {
                        let change = Units.displayWeight(last.kg - first.kg, store.units)
                        Text("\(change >= 0 ? "+" : "")\(Units.formatNumber(change, maxFractionDigits: 1)) \(store.units.weightUnit) since \(first.date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                NumberField(title: "Today's weight", value: $newWeight, fractionDigits: 1, unit: store.units.weightUnit)
                Button("Log weight") {
                    store.logWeight(Units.kilograms(fromDisplay: newWeight, store.units))
                    newWeight = 0
                    Haptics.success()
                }
                .disabled(newWeight <= 0)
            } footer: {
                Text("Weigh in at the same time of day, a few times a week. Your calorie targets update with your latest weight.")
            }
            Section("History") {
                ForEach(entries.reversed()) { entry in
                    HStack {
                        Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Text(Units.formatBodyWeight(entry.kg, store.units))
                            .foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            store.deleteWeight(entry)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .navigationTitle("Body weight")
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
    }
}

struct PricesView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        Form {
            Section {
                Text(store.foods.pricesNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if !store.state.priceOverrides.isEmpty {
                    Button("Reset all prices to defaults", role: .destructive) {
                        store.state.priceOverrides = [:]
                    }
                }
            }
            ForEach(Aisle.allCases) { aisle in
                Section(aisle.title) {
                    ForEach(store.foods.ingredients.filter { $0.aisle == aisle }) { ingredient in
                        VStack(alignment: .leading, spacing: 2) {
                            NumberField(title: ingredient.name, value: binding(for: ingredient), fractionDigits: 2, unit: nil)
                            Text("per \(ingredient.packLabel)\(ingredient.byWeight ? " (sold by weight)" : "")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Grocery prices ($)")
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
    }

    private func binding(for ingredient: Ingredient) -> Binding<Double> {
        Binding(
            get: { store.price(for: ingredient) },
            set: { store.setPrice($0, for: ingredient) }
        )
    }
}
