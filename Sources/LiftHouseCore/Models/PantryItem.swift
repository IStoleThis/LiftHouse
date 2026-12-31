import Foundation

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

    var isExpired: Bool {
        guard let expiresOn else { return false }
        return Calendar.current.startOfDay(for: expiresOn) < Calendar.current.startOfDay(for: Date())
    }

    var expiresSoon: Bool {
        guard let expiresOn else { return false }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: expiresOn).day ?? 99
        return (0...3).contains(days)
    }
}
