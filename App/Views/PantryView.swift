import SwiftUI
import UIKit
import Vision

struct PantryView: View {
    @EnvironmentObject private var store: AppStore
    @State private var name = ""
    @State private var quantity = "1"
    @State private var unit = "items"
    @State private var selectedIngredientId = ""
    @State private var location: PantryLocation = .pantry
    @State private var hasExpiration = false
    @State private var expiration = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var showingCamera = false
    @State private var scanText = ""

    var body: some View {
        List {
            Section {
                Button {
                    showingCamera = true
                } label: {
                    Label("Scan pantry item with camera", systemImage: "camera")
                }
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                if !scanText.isEmpty {
                    Text("Text detected: \(scanText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Scanning reads visible package text. Check the item name and enter the quantity and expiration date yourself before saving.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Scan")
            }

            Section("Add to inventory") {
                Picker("Match a food", selection: $selectedIngredientId) {
                    Text("Custom / not listed").tag("")
                    ForEach(store.foods.ingredients) { ingredient in
                        Text(ingredient.name).tag(ingredient.id)
                    }
                }
                .onChange(of: selectedIngredientId) { id in
                    if let ingredient = store.foods.ingredient(id) {
                        name = ingredient.name
                        unit = ingredient.unit.rawValue
                    }
                }
                TextField("Food name", text: $name)
                    .textInputAutocapitalization(.words)
                HStack {
                    TextField("Quantity", text: $quantity)
                        .keyboardType(.decimalPad)
                    TextField("Unit (g, ml, pieces…)", text: $unit)
                        .textInputAutocapitalization(.never)
                }
                Picker("Stored in", selection: $location) {
                    ForEach(PantryLocation.allCases) { place in
                        Text(place.title).tag(place)
                    }
                }
                Toggle("Has expiration date", isOn: $hasExpiration)
                if hasExpiration {
                    DatePicker("Expires on", selection: $expiration, displayedComponents: .date)
                }
                Button {
                    addItem()
                } label: {
                    Label("Save pantry item", systemImage: "plus.circle.fill")
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          (Double(quantity) ?? 0) <= 0 || unit.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if !store.state.pantryItems.isEmpty {
                Section("Meals from your pantry") {
                    ForEach(suggestedRecipes.prefix(8)) { recipe in
                        NavigationLink {
                            RecipeDetailView(recipeId: recipe.id, mealId: nil)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(recipe.name).font(.headline)
                                Text("\\(Int(store.pantryCoverage(for: recipe) * 100))% of ingredients on hand · \\(recipe.minutes) min")
                                    .font(.caption).foregroundStyle(.secondary)
                                if store.pantryExpiringMatches(for: recipe) > 0 {
                                    Label("Uses food expiring soon", systemImage: "clock")
                                        .font(.caption).foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                }
            }

            Section {
                if store.pantryItemsByExpiry.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "basket").font(.largeTitle).foregroundStyle(.secondary)
                        Text("Your pantry is empty").font(.headline)
                        Text("Scan or add food you already have. LiftHouse can then compare recipes against your inventory.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 20)
                } else {
                    ForEach(store.pantryItemsByExpiry) { item in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: item.location == .freezer ? "snowflake" : (item.location == .refrigerator ? "refrigerator" : "cabinet"))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name).font(.headline)
                                Text("\(Units.formatNumber(item.quantity, maxFractionDigits: 2)) \(item.unit) · \(item.location.title)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let date = item.expiresOn {
                                    Text(item.isExpired ? "Expired · \(date.formatted(date: .abbreviated, time: .omitted))" :
                                         "Expires \(date.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(item.isExpired || item.expiresSoon ? Color.orange : Color.secondary)
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                store.deletePantryItem(item.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            } header: {
                Text("Your inventory (\(store.state.pantryItems.count))")
            } footer: {
                Text("Expiration dates are reminders, not a food-safety guarantee. Check food condition and storage guidance before using it.")
            }
        }
        .navigationTitle("Pantry")
        .sheet(isPresented: $showingCamera) {
            PantryCamera { image in
                readText(from: image)
            }
            .ignoresSafeArea()
        }
    }

    private var suggestedRecipes: [Recipe] {
        store.foods.recipes.filter { !$0.items.isEmpty && store.pantryCoverage(for: $0) > 0 }
            .sorted { first, second in
                let firstExpiring = store.pantryExpiringMatches(for: first)
                let secondExpiring = store.pantryExpiringMatches(for: second)
                if firstExpiring != secondExpiring { return firstExpiring > secondExpiring }
                let firstCoverage = store.pantryCoverage(for: first)
                let secondCoverage = store.pantryCoverage(for: second)
                if abs(firstCoverage - secondCoverage) > 0.001 { return firstCoverage > secondCoverage }
                return first.minutes < second.minutes
            }
    }

    private func addItem() {
        guard let amount = Double(quantity), amount.isFinite, amount > 0 else { return }
        let item = PantryItem(ingredientId: selectedIngredientId.isEmpty ? nil : selectedIngredientId,
                              name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                              quantity: amount, unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
                              expiresOn: hasExpiration ? expiration : nil, location: location)
        store.savePantryItem(item)
        name = ""
        quantity = "1"
        unit = "items"
        selectedIngredientId = ""
        hasExpiration = false
        scanText = ""
    }

    private func readText(from image: UIImage) {
        guard let cgImage = image.cgImage else { return }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: cgImage).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            scanText = lines.joined(separator: " · ")
            if let candidate = lines.first(where: { $0.rangeOfCharacter(from: .letters) != nil }) {
                name = candidate
            }
        } catch {
            scanText = "Couldn't read text from that photo. Enter the item manually."
        }
    }
}

private struct PantryCamera: UIViewControllerRepresentable {
    let onCapture: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCapture: onCapture) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onCapture: (UIImage) -> Void
        init(onCapture: @escaping (UIImage) -> Void) { self.onCapture = onCapture }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { onCapture(image) }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}
