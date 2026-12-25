import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore
    @State private var step = 0

    private var titles: [String] {
        store.state.trainingMode == .calisthenics
            ? ["Welcome", "About you", "Bodyweight", "Equipment", "Schedule", "Household"]
            : ["Welcome", "About you", "Your lifts", "Bodyweight", "Equipment", "Schedule", "Household"]
    }
    private var lastStep: Int { titles.count - 1 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(step), total: Double(lastStep))
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                content
                footer
            }
            .navigationTitle(titles[step])
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
        }
    }

    @ViewBuilder private var content: some View {
        if store.state.trainingMode == .calisthenics {
            switch step {
            case 0:
                WelcomeStep(units: $store.state.units, trainingMode: $store.state.trainingMode)
            case 1:
                Form { BodySection(profile: $store.state.profile, units: store.state.units) }
                    .scrollDismissesKeyboard(.interactively)
            case 2:
                Form { BodyweightSection(strength: $store.state.strength) }
                    .scrollDismissesKeyboard(.interactively)
            case 3:
                Form { CalisthenicsEquipmentSection(equipment: $store.state.equipment) }
            case 4:
                Form { ScheduleSection(schedule: $store.state.schedule) }
            default:
                Form {
                    HouseholdSection(household: $store.state.household)
                    BudgetSection(household: $store.state.household)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        } else {
            switch step {
            case 0:
                WelcomeStep(units: $store.state.units, trainingMode: $store.state.trainingMode)
            case 1:
                Form { BodySection(profile: $store.state.profile, units: store.state.units) }
                    .scrollDismissesKeyboard(.interactively)
            case 2:
                Form { LiftMaxesSection(strength: $store.state.strength, units: store.state.units) }
                    .scrollDismissesKeyboard(.interactively)
            case 3:
                Form { BodyweightSection(strength: $store.state.strength) }
                    .scrollDismissesKeyboard(.interactively)
            case 4:
                Form { EquipmentSection(equipment: $store.state.equipment, units: store.state.units) }
                    .scrollDismissesKeyboard(.interactively)
            case 5:
                Form { ScheduleSection(schedule: $store.state.schedule) }
            default:
                Form {
                    HouseholdSection(household: $store.state.household)
                    BudgetSection(household: $store.state.household)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
    }
    private var footer: some View {
        HStack {
            if step > 0 {
                Button("Back") { withAnimation { step -= 1 } }
                    .buttonStyle(.bordered)
            }
            Spacer()
            Button {
                if step == lastStep {
                    store.completeOnboarding()
                } else {
                    withAnimation { step += 1 }
                }
            } label: {
                Text(step == lastStep ? "Build my plan" : "Next")
                    .frame(minWidth: 120)
            }
            .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding()
        .background(.bar)
    }
}

private struct WelcomeStep: View {
    @Binding var units: UnitSystem
    @Binding var trainingMode: TrainingMode

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 24)
                Text("LiftHouse")
                    .font(.largeTitle.weight(.bold))
                Text("Short home workouts that adapt to you, plus meal plans, a grocery list and a budget for your whole household.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Picker("Workout style", selection: $trainingMode) {
                    ForEach(TrainingMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                Text(trainingMode.detail).font(.footnote).foregroundStyle(.secondary)
                Picker("Units", selection: $units) {
                    ForEach(UnitSystem.allCases) { system in
                        Text(system.title).tag(system)
                    }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 14) {
                    feature("timer", "Workouts that fit your time", "20-45 minute sessions built from your maxes and your equipment.")
                    feature("leaf.fill", "Built so you don't burn out", "A 4-week wave with an easy week, a quick version for busy days, and it backs off when you're beat.")
                    feature("bell.fill", "A nudge every day", "Reminders that tell you exactly what today's session is.")
                    feature("fork.knife", "Meals for everyone", "Calorie and protein targets per meal, scaled for your household and your budget.")
                }
                Text("Setup takes about 3 minutes. You can change everything later.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
