import SwiftUI
import UIKit
import Vision
import VisionKit
import AVFoundation
import Foundation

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
    @State private var showingBarcodeScanner = false
    @State private var barcode = ""
    @State private var brand = ""
    @State private var weeklyUsage = ""
    @State private var fullness = 100.0
    @State private var barcodeMessage = ""
    @State private var lookingUpBarcode = false
    @State private var scannerUnavailable = false
    @State private var recipeToPlan: Recipe?

    var body: some View {
        List {
            Section {
                Button {
                    requestBarcodeScanner()
                } label: {
                    Label("Scan product barcode", systemImage: "barcode.viewfinder")
                }
                .disabled(lookingUpBarcode)
                Button {
                    showingCamera = true
                } label: {
                    Label("Scan package text", systemImage: "text.viewfinder")
                }
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                if !scanText.isEmpty {
                    Text("Text detected: \(scanText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    TextField("Enter barcode manually", text: $barcode)
                        .keyboardType(.numberPad)
                    Button("Look up") { Task { await lookupBarcode(barcode) } }
                        .disabled(barcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || lookingUpBarcode)
                }
                if lookingUpBarcode {
                    ProgressView("Looking up product…")
                }
                if !barcodeMessage.isEmpty {
                    Text(barcodeMessage).font(.caption).foregroundStyle(.secondary)
                }
                Text("Barcode details are looked up from Open Food Facts. Confirm the product and enter your amount, weekly use and expiration date before saving.")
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
                TextField("Brand (optional)", text: $brand)
                    .textInputAutocapitalization(.words)
                if !barcode.isEmpty {
                    LabeledContent("Barcode", value: barcode)
                }
                HStack {
                    TextField("Package size / amount", text: $quantity)
                        .keyboardType(.decimalPad)
                    TextField("Unit (g, ml, pieces…)", text: $unit)
                        .textInputAutocapitalization(.never)
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("How full is it?")
                        Spacer()
                        Text("\(Int(fullness))%").monospacedDigit().foregroundStyle(.secondary)
                    }
                    Slider(value: $fullness, in: 0...100, step: 5)
                    if let amount = Double(quantity), amount > 0 {
                        Text("Estimated amount left: \(Units.formatNumber(amount * fullness / 100, maxFractionDigits: 2)) \(unit)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                TextField("How much do you use per week? (optional)", text: $weeklyUsage)
                    .keyboardType(.decimalPad)
                Text("Use the same unit as above. LiftHouse adds it to Groceries when the estimate drops to seven days or less.")
                    .font(.caption).foregroundStyle(.secondary)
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
                        HStack {
                            NavigationLink {
                                RecipeDetailView(recipeId: recipe.id, mealId: nil)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(recipe.name).font(.headline)
                                    Text("\(Int(store.pantryCoverage(for: recipe) * 100))% of ingredients on hand · \(recipe.minutes) min")
                                        .font(.caption).foregroundStyle(.secondary)
                                    if store.pantryExpiringMatches(for: recipe) > 0 {
                                        Label("Uses food expiring within 7 days", systemImage: "clock")
                                            .font(.caption).foregroundStyle(.orange)
                                    }
                                }
                            }
                            Spacer(minLength: 4)
                            if store.pantryExpiringMatches(for: recipe) > 0 {
                                Button {
                                    recipeToPlan = recipe
                                } label: {
                                    Image(systemName: "calendar.badge.plus")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Plan \(recipe.name) before food expires")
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
                                if let brand = item.brand, !brand.isEmpty {
                                    Text(brand).font(.caption).foregroundStyle(.secondary)
                                }
                                Text("\(Units.formatNumber(item.quantity, maxFractionDigits: 2)) \(item.unit) left · \(item.location.title)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let days = item.estimatedDaysRemaining {
                                    Label("About \(Int(ceil(days))) days left at your current use", systemImage: "chart.line.downtrend.xyaxis")
                                        .font(.caption)
                                        .foregroundStyle(item.needsRestock ? Color.orange : Color.secondary)
                                }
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
        .sheet(isPresented: $showingBarcodeScanner) {
            PantryBarcodeScanner { code in
                showingBarcodeScanner = false
                Task { await lookupBarcode(code) }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $recipeToPlan) { recipe in
            PantryRecipePlanSheet(recipe: recipe)
                .environmentObject(store)
        }
        .alert("Barcode scanner unavailable", isPresented: $scannerUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Use an iPhone with camera access, or type the barcode in the product details.")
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
        let remaining = amount * fullness / 100
        guard remaining > 0 else { return }
        let item = PantryItem(ingredientId: selectedIngredientId.isEmpty ? nil : selectedIngredientId,
                              name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                              quantity: remaining, unit: unit.trimmingCharacters(in: .whitespacesAndNewlines),
                              expiresOn: hasExpiration ? expiration : nil, location: location,
                              barcode: barcode.isEmpty ? nil : barcode,
                              brand: brand.isEmpty ? nil : brand,
                              weeklyUsage: Double(weeklyUsage).flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
                              packageSize: amount)
        store.savePantryItem(item)
        name = ""
        quantity = "1"
        unit = "items"
        selectedIngredientId = ""
        hasExpiration = false
        scanText = ""
        barcode = ""
        brand = ""
        weeklyUsage = ""
        fullness = 100
        barcodeMessage = ""
    }



    private func requestBarcodeScanner() {
        guard DataScannerViewController.isSupported else {
            scannerUnavailable = true
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showingBarcodeScanner = DataScannerViewController.isAvailable
            if !showingBarcodeScanner { scannerUnavailable = true }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted && DataScannerViewController.isAvailable {
                        showingBarcodeScanner = true
                    } else {
                        scannerUnavailable = true
                    }
                }
            }
        default:
            scannerUnavailable = true
        }
    }

    private func lookupBarcode(_ code: String) async {
        barcode = code
        lookingUpBarcode = true
        defer { lookingUpBarcode = false }
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,brands,quantity,allergens_tags") else {
            barcodeMessage = "That barcode could not be looked up. You can enter the product manually."
            return
        }
        do {
            var request = URLRequest(url: url)
            request.setValue("LiftHouse iOS pantry scanner", forHTTPHeaderField: "User-Agent")
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(OpenFoodFactsResponse.self, from: data)
            guard response.status == 1, let product = response.product else {
                barcodeMessage = "No product was found for barcode \(code). Enter its details manually."
                return
            }
            if let productName = product.productName, !productName.isEmpty {
                name = productName
                let normalized = productName.lowercased()
                if let match = store.foods.ingredients.first(where: {
                    $0.name.lowercased() == normalized || normalized.contains($0.name.lowercased())
                }) {
                    selectedIngredientId = match.id
                    unit = match.unit.rawValue
                }
            }
            brand = product.brands ?? ""
            barcodeMessage = [
                product.quantity.map { "Package: \($0)" },
                product.allergensTags?.isEmpty == false ? "Declared allergens: \(product.allergensTags!.map { $0.replacingOccurrences(of: "en:", with: "").replacingOccurrences(of: "-", with: " ") }.joined(separator: ", "))" : nil
            ].compactMap { $0 }.joined(separator: " · ")
            if barcodeMessage.isEmpty { barcodeMessage = "Product found. Check the details before saving." }
        } catch {
            barcodeMessage = "Product lookup failed. Check your connection and enter the details manually."
        }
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


private struct OpenFoodFactsResponse: Decodable {
    let status: Int?
    let product: OpenFoodFactsProduct?
}

private struct OpenFoodFactsProduct: Decodable {
    let productName: String?
    let brands: String?
    let quantity: String?
    let allergensTags: [String]?

    enum CodingKeys: String, CodingKey {
        case productName = "product_name"
        case brands, quantity
        case allergensTags = "allergens_tags"
    }
}

private struct PantryBarcodeScanner: UIViewControllerRepresentable {
    let onDetect: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDetect: onDetect) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        do { try scanner.startScanning() } catch {}
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onDetect: (String) -> Void
        private var didDetect = false

        init(onDetect: @escaping (String) -> Void) { self.onDetect = onDetect }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !didDetect else { return }
            for item in addedItems {
                if case .barcode(let barcode) = item, let value = barcode.payloadStringValue, !value.isEmpty {
                    didDetect = true
                    onDetect(value)
                    return
                }
            }
        }
    }
}

private struct PantryRecipePlanSheet: View {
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
                    Text("Choose when to cook this so you can use the pantry food before its expiration date.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Add to your week") {
                    Picker("Day", selection: $day) {
                        ForEach(0..<7, id: \.self) { index in
                            Text(store.planDate(day: index).formatted(.dateTime.weekday(.wide))).tag(index)
                        }
                    }
                    Picker("Meal", selection: $slot) {
                        ForEach(MealSlot.allCases.filter { $0 != .snack || store.state.household.includeSnack }) { item in
                            Text(item.title).tag(item)
                        }
                    }
                }
            }
            .navigationTitle("Use before expiry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add to week") {
                        store.addRecipeToWeek(recipe.id, day: day, slot: slot)
                        dismiss()
                    }
                }
            }
        }
    }
}
