import Foundation

enum DietaryPreference: String, Codable, CaseIterable, Identifiable {
    case anything
    case vegetarian
    case vegan

    var id: String { rawValue }
    var title: String {
        switch self {
        case .anything: return "No diet preference"
        case .vegetarian: return "Vegetarian"
        case .vegan: return "Vegan"
        }
    }
}

enum PantryLocation: String, Codable, CaseIterable, Identifiable {
    case pantry
    case refrigerator
    case freezer

    var id: String { rawValue }
    var title: String {
        switch self {
        case .pantry: return "Pantry"
        case .refrigerator: return "Refrigerator"
        case .freezer: return "Freezer"
        }
    }
}

/// One item currently on hand. Quantities use the ingredient's base unit when linked to a catalog ingredient.
struct PantryItem: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var ingredientId: String?
    var name: String
    var quantity: Double
    var unit: String
    var expiresOn: Date?
    var location: PantryLocation = .pantry
    /// Optional product lookup details from the scanned barcode.
    var barcode: String?
    var brand: String?
    /// Estimated weekly consumption in the same unit as quantity.
    var weeklyUsage: Double?
    /// Full package amount, used when the user marks a pantry item as restocked.
    var packageSize: Double?

    var estimatedDaysRemaining: Double? {
        guard let weeklyUsage, weeklyUsage.isFinite, weeklyUsage > 0,
              quantity.isFinite, quantity >= 0 else { return nil }
        return quantity / weeklyUsage * 7
    }

    var needsRestock: Bool {
        guard let days = estimatedDaysRemaining else { return false }
        return days <= 7
    }

    var isExpired: Bool {
        guard let expiresOn else { return false }
        return Calendar.current.startOfDay(for: expiresOn) < Calendar.current.startOfDay(for: Date())
    }

    var expiresSoon: Bool {
        guard let expiresOn else { return false }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: expiresOn).day ?? 99
        return (0...7).contains(days)
    }
}
