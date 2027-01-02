import Foundation
import Security
import SwiftUI

struct ShareACartSettingsView: View {
    @State private var apiKey = ""
    @State private var isTesting = false
    @State private var statusMessage: String?
    @State private var isConnected = false

    private let developerPortal = URL(string: "https://share-a-cart.com/developers")!

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Connect LiftHouse to Share-A-Cart")
                        .font(.headline)
                    Text("Create your own Share-A-Cart project app, then paste its API key here. LiftHouse stores the key in this iPhone's Keychain.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Link(destination: developerPortal) {
                        Label("Get your Share-A-Cart API key", systemImage: "arrow.up.right.square")
                    }
                    .padding(.top, 2)
                }
                .padding(.vertical, 4)
            } header: {
                Text("Set up your key")
            } footer: {
                Text("On the Share-A-Cart developer site, sign in, open Your apps, create an app, and copy its sac_live_… key. Share-A-Cart only displays the full key once. If you lose it, create a replacement key.")
            }

            Section {
                SecureField("sac_live_… API key", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .privacySensitive()

                Button {
                    Task { await saveAndTest() }
                } label: {
                    HStack {
                        if isTesting {
                            ProgressView()
                        }
                        Text(isTesting ? "Testing connection…" : "Save key & test connection")
                    }
                }
                .disabled(isTesting || !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("sac_live_"))

                if ShareACartKeychain.hasSavedKey {
                    Button("Remove saved key", role: .destructive) {
                        do {
                            try ShareACartKeychain.delete()
                            apiKey = ""
                            statusMessage = "Saved key removed from this device."
                            isConnected = false
                        } catch {
                            statusMessage = "Couldn't remove the saved key: \(error.localizedDescription)"
                        }
                    }
                }

                if let statusMessage {
                    Label(statusMessage, systemImage: isConnected ? "checkmark.circle.fill" : "info.circle")
                        .font(.footnote)
                        .foregroundStyle(isConnected ? Color.green : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("API key")
            }

            Section {
                Text("Project keys are currently in beta. Carts created with this key belong to the Share-A-Cart app you created, not your personal Share-A-Cart cart history. Your key is sent securely to Share-A-Cart only when LiftHouse connects.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Important")
            }
        }
        .navigationTitle("Share-A-Cart")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let savedKey = try? ShareACartKeychain.read() {
                apiKey = savedKey
            }
        }
    }

    @MainActor
    private func saveAndTest() async {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.hasPrefix("sac_live_") else {
            statusMessage = "That doesn't look like a Share-A-Cart project key."
            isConnected = false
            return
        }

        isTesting = true
        statusMessage = nil
        isConnected = false
        defer { isTesting = false }

        do {
            try ShareACartKeychain.save(key)
            try await ShareACartClient.testConnection(apiKey: key)
            statusMessage = "Connected. LiftHouse can reach Share-A-Cart."
            isConnected = true
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}

private enum ShareACartKeychain {
    private static let service = Bundle.main.bundleIdentifier ?? "LiftHouse"
    private static let account = "share-a-cart-project-api-key"

    static var hasSavedKey: Bool {
        (try? read()) != nil
    }

    static func read() throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return value
    }

    static func save(_ value: String) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var insert = query
            attributes.forEach { insert[$0.key] = $0.value }
            let addStatus = SecItemAdd(insert as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
            }
        } else if status != errSecSuccess {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func delete() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }
}

private enum ShareACartClient {
    static func testConnection(apiKey: String) async throws {
        let endpoint = URL(string: "https://share-a-cart.com/mcp")!
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": [
                "protocolVersion": "2025-03-26",
                "capabilities": [String: Any](),
                "clientInfo": [
                    "name": "LiftHouse",
                    "version": "1.0.0"
                ]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw connectionError("Share-A-Cart returned an invalid response.")
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw connectionError("Share-A-Cart rejected this key. Check that it is correct and hasn't been revoked.")
            }
            if http.statusCode == 429 {
                throw connectionError("Share-A-Cart rate limit reached. Please wait a moment and try again.")
            }
            throw connectionError("Share-A-Cart returned HTTP \(http.statusCode). Please try again.")
        }

        var responseData = data
        if (try? JSONSerialization.jsonObject(with: responseData)) == nil,
           let text = String(data: data, encoding: .utf8),
           let dataLine = text.split(separator: "\n").first(where: { $0.hasPrefix("data:") }) {
            responseData = Data(String(dataLine.dropFirst(5)).trimmingCharacters(in: .whitespaces).utf8)
        }

        guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            throw connectionError("Share-A-Cart responded, but LiftHouse couldn't read its connection response.")
        }
        if let error = json["error"] as? [String: Any] {
            let message = error["message"] as? String ?? "The server reported a connection error."
            throw connectionError(message)
        }
        guard json["result"] is [String: Any] else {
            throw connectionError("Share-A-Cart didn't complete the expected MCP connection handshake.")
        }
    }

    private static func connectionError(_ message: String) -> NSError {
        NSError(domain: "ShareACartConnection", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }
}
