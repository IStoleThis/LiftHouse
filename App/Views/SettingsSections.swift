import SwiftUI

// Form sections shared by onboarding and the Me tab.

struct BodySection: View {
    @Binding var profile: BodyProfile
    let units: UnitSystem

    var body: some View {
        Section {
            TextField("Name (optional)", text: $profile.name)
            Picker("Sex", selection: $profile.sex) {
                ForEach(Sex.allCases) { sex in
                    Text(sex.title).tag(sex)
                }
            }
            Stepper("Age: \(profile.age)", value: $profile.age, in: 18...90)
            HeightRow(heightCm: $profile.heightCm, units: units)
            NumberField(title: "Weight", value: .weight($profile.weightKg, units: units), fractionDigits: 1, unit: units.weightUnit)
        } header: {
            Text("About you")
        } footer: {
            Text("Used to estimate your calorie needs. LiftHouse is designed for adults.")
        }

        Section {
            Picker("Goal", selection: $profile.goal) {
                ForEach(Goal.allCases) { goal in
                    Text(goal.title).tag(goal)
                }
            }
            .pickerStyle(.segmented)
            Text(profile.goal.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Picker("Daily activity", selection: $profile.activity) {
                ForEach(ActivityLevel.allCases) { level in
                    Text(level.title).tag(level)
                }
            }
            Text(profile.activity.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("Goal")
        }
    }
}

struct HeightRow: View {
    @Binding var heightCm: Double
    let units: UnitSystem

    var body: some View {
        if units == .imperial {
            HStack {
                Text("Height")
                Spacer()
                Picker("Feet", selection: feet) {
                    ForEach(4...7, id: \.self) { value in
                        Text("\(value) ft").tag(value)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                Picker("Inches", selection: inches) {
                    ForEach(0...11, id: \.self) { value in
                        Text("\(value) in").tag(value)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
        } else {
            NumberField(title: "Height", value: $heightCm, fractionDigits: 0, unit: "cm")
        }
    }

    private var feet: Binding<Int> {
        Binding(
            get: { min(max(Units.feetAndInches(heightCm).feet, 4), 7) },
            set: { heightCm = Units.centimeters(feet: $0, inches: Units.feetAndInches(heightCm).inches) }
        )
    }

    private var inches: Binding<Int> {
        Binding(
            get: { Units.feetAndInches(heightCm).inches },
            set: { heightCm = Units.centimeters(feet: Units.feetAndInches(heightCm).feet, inches: $0) }
        )
    }
}

struct LiftMaxesSection: View {
    @Binding var strength: StrengthProfile
    let units: UnitSystem
    @State private var estimating: Lift?

    var body: some View {
        Section {
            ForEach(Lift.allCases) { lift in
                HStack {
                    NumberField(title: lift.name, value: binding(for: lift), fractionDigits: 0, unit: units.weightUnit, prompt: "?")
                    Button {
                        estimating = lift
                    } label: {
                        Image(systemName: "function")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Estimate \(lift.name) from a set")
                }
            }
        } header: {
            Text("One-rep maxes")
        } footer: {
            Text("Don't know one? Leave it blank (the plan starts conservatively and your first top sets correct it), or tap ƒ to estimate it from a recent set.")
        }
        .sheet(item: $estimating) { lift in
            OneRepMaxEstimator(lift: lift, units: units) { kg in
                strength.setOneRepMax(kg, for: lift)
            }
        }
    }

    private func binding(for lift: Lift) -> Binding<Double> {
        Binding(
            get: { Units.displayWeight(strength.oneRepMax(lift), units) },
            set: { strength.setOneRepMax(Units.kilograms(fromDisplay: $0, units), for: lift) }
        )
    }
}

struct OneRepMaxEstimator: View {
    let lift: Lift
    let units: UnitSystem
    let onUse: (Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var weight: Double = 0
    @State private var reps = 5

    private var estimateKg: Double {
        StrengthProfile.estimateOneRepMax(weight: Units.kilograms(fromDisplay: weight, units), reps: reps)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberField(title: "Weight lifted", value: $weight, fractionDigits: 1, unit: units.weightUnit)
                    Stepper("Reps: \(reps)", value: $reps, in: 1...12)
                } footer: {
                    Text("Use a recent set with good form. Estimates are most accurate under 10 reps.")
                }
                Section {
                    HStack {
                        Text("Estimated 1RM")
                        Spacer()
                        Text(estimateKg > 0 ? Units.formatWeight(estimateKg, units) : "–")
                            .font(.title3.weight(.semibold))
                    }
                }
            }
            .navigationTitle(lift.name)
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") {
                        onUse(estimateKg)
                        dismiss()
                    }
                    .disabled(estimateKg <= 0)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct BodyweightSection: View {
    @Binding var strength: StrengthProfile

    var body: some View {
        Section {
            ForEach(BodyweightTest.allCases) { test in
                VStack(alignment: .leading, spacing: 2) {
                    NumberField(title: test.name, value: binding(for: test), fractionDigits: 0, unit: "reps")
                    Text(test.prompt)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Max reps")
        } footer: {
            Text("Zero is fine. Pull-ups start with negatives and ring rows, push-ups with an incline.")
        }
    }

    private func binding(for test: BodyweightTest) -> Binding<Double> {
        Binding(
            get: { Double(strength.reps(test)) },
            set: { strength.setReps(Int($0.rounded()), for: test) }
        )
    }
}

struct EquipmentSection: View {
    @Binding var equipment: Equipment
    let units: UnitSystem

    var body: some View {
        Section {
            Toggle("Barbell & plates", isOn: $equipment.barbell)
            if equipment.barbell {
                NumberField(title: "Empty bar", value: .weight($equipment.barKg, units: units), fractionDigits: 1, unit: units.weightUnit)
                Toggle("Squat rack or bench uprights", isOn: $equipment.rack)
            }
            Toggle("Flat bench", isOn: $equipment.bench)
            Toggle("Pull-up bar", isOn: $equipment.pullUpBar)
            Toggle("Gymnastic rings", isOn: $equipment.rings)
            Toggle("Kettlebell", isOn: $equipment.kettlebell)
            if equipment.kettlebell {
                NumberField(title: "Kettlebell", value: .weight($equipment.kettlebellKg, units: units), fractionDigits: 1, unit: units.weightUnit)
            }
            Toggle("Dumbbells (one fixed pair)", isOn: $equipment.dumbbells)
            if equipment.dumbbells {
                NumberField(title: "Each dumbbell", value: .weight($equipment.dumbbellKg, units: units), fractionDigits: 1, unit: units.weightUnit)
            }
        } header: {
            Text("Equipment")
        } footer: {
            Text("Without a rack, squats become goblet and split squats and bench days use the floor press. Fixed weights progress by adding reps.")
        }
    }
}

struct ScheduleSection: View {
    @Binding var schedule: TrainingSchedule

    private var symbols: [String] { Calendar.current.shortWeekdaySymbols }

    var body: some View {
        Section {
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { weekday in
                    let selected = schedule.workoutWeekdays.contains(weekday)
                    Button {
                        toggle(weekday)
                    } label: {
                        Text(String(symbols[weekday - 1].prefix(2)))
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(selected ? Theme.accent : Color(.tertiarySystemFill),
                                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .foregroundStyle(selected ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
            Text("\(schedule.daysPerWeek) workouts a week. The other days are 15-minute recovery days.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Picker("Session length", selection: $schedule.sessionMinutes) {
                ForEach(TrainingSchedule.sessionLengths, id: \.self) { minutes in
                    Text("\(minutes) min").tag(minutes)
                }
            }
            Picker("Workout split", selection: splitBinding) {
                ForEach(WorkoutSplit.allCases) { split in
                    Text(split.title).tag(split)
                }
            }
            Text(schedule.selectedSplit.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("Training days")
        } footer: {
            Text("Pick 2-5 days. Three is the sweet spot for most people. Sessions are trimmed to fit your time; the main lift always stays.")
        }

        Section {
            Toggle("Daily reminder", isOn: $schedule.remindersOn)
            if schedule.remindersOn {
                DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                Toggle("Remind me on recovery days too", isOn: $schedule.restDayReminders)
            }
            Picker("Meal plan & shopping day", selection: $schedule.shoppingWeekday) {
                ForEach(1...7, id: \.self) { weekday in
                    Text(Calendar.current.weekdaySymbols[weekday - 1]).tag(weekday)
                }
            }
            Toggle("Grocery day reminder", isOn: $schedule.shoppingReminderOn)
        } header: {
            Text("Reminders")
        }
    }

    private var splitBinding: Binding<WorkoutSplit> {\n        Binding(get: { schedule.selectedSplit }, set: { schedule.workoutSplit = $0 })\n    }\n\n    private func toggle(_ weekday: Int) {
        if schedule.workoutWeekdays.contains(weekday) {
            if schedule.workoutWeekdays.count > TrainingSchedule.allowedDays.lowerBound {
                schedule.workoutWeekdays.remove(weekday)
            }
        } else if schedule.workoutWeekdays.count < TrainingSchedule.allowedDays.upperBound {
            schedule.workoutWeekdays.insert(weekday)
        }
    }

    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                var components = DateComponents()
                components.hour = schedule.reminderHour
                components.minute = schedule.reminderMinute
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                schedule.reminderHour = components.hour ?? 17
                schedule.reminderMinute = components.minute ?? 30
            }
        )
    }
}

struct HouseholdSection: View {
    @Binding var household: Household

    var body: some View {
        Section {
            Stepper("Other adults: \(household.adults)", value: $household.adults, in: 0...10)
            Stepper("Kids: \(household.kids)", value: $household.kids, in: 0...10)
            if household.adults + household.kids > 0 {
                Toggle("Breakfast for everyone", isOn: $household.shareBreakfast)
                Toggle("Lunch for everyone", isOn: $household.shareLunch)
                Toggle("Dinner for everyone", isOn: $household.shareDinner)
            }
            Toggle("Lunch = last night's leftovers", isOn: $household.leftoversForLunch)
            Toggle("Daily snack for me", isOn: $household.includeSnack)
        } header: {
            Text("Household")
        } footer: {
            Text("Recipes scale to your portion (sized to your calories) plus one standard serving per adult and about 60% for each kid.")
        }
    }
}

struct BudgetSection: View {
    @Binding var household: Household

    var body: some View {
        Section {
            NumberField(title: "Weekly budget ($)", value: $household.weeklyBudget, fractionDigits: 0)
            Slider(value: $household.weeklyBudget, in: 30...600, step: 5)
        } header: {
            Text("Grocery budget")
        } footer: {
            Text("The planner swaps in cheaper meals until the week fits. Edit prices in Me > Grocery prices.")
        }
    }
}

struct CalisthenicsEquipmentSection: View {
    @Binding var equipment: Equipment

    var body: some View {
        Section {
            Toggle("Pull-up bar", isOn: $equipment.pullUpBar)
            Toggle("Gymnastic rings", isOn: $equipment.rings)
        } header: {
            Text("Bodyweight equipment")
        } footer: {
            Text("Both are optional. If you don't have them, LiftHouse uses floor-based alternatives. No weights are used in this mode.")
        }
    }
}
