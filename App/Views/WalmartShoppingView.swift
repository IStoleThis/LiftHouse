import SwiftUI

/// A transparent Walmart handoff: LiftHouse prepares quantities and opens Walmart's
/// public product-search pages. It does not sign in or claim to modify a Walmart cart.
struct WalmartShoppingItem: Identifiable {
    let id: String
    let name: String
    let quantity: String
    let estimatedPrice: String?

    var searchURL: URL? {
        var components = URLComponents(string: "https://www.walmart.com/search")
        components?.queryItems = [URLQueryItem(name: "q", value: name)]
        return components?.url
    }

    var shareLine: String { "• \(name) — \(quantity)" }
}

struct WalmartShoppingView: View {
    let title: String
    let items: [WalmartShoppingItem]
    let footer: String

    private var shoppingText: String {
        ([title, "Walmart shopping list", ""] + items.map(\.shareLine)).joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Ready to shop", systemImage: "cart")
                        .font(.headline)
                    Text("Review each ingredient, then search Walmart for a matching product. LiftHouse keeps the recipe quantities together so you can add the right sizes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    ShareLink(item: shoppingText) {
                        Label("Share shopping list", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Section("Ingredients") {
                    ForEach(items) { item in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name).font(.body.weight(.medium))
                                Text(item.quantity)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let price = item.estimatedPrice {
                                    Text("LiftHouse estimate: \(price)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if let url = item.searchURL {
                                Link(destination: url) {
                                    Label("Find", systemImage: "magnifyingglass")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }

                Section {
                    Text(footer)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Shop at Walmart")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
