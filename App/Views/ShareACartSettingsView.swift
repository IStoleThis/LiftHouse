import Foundation
import Security
import SwiftUI

struct ShareACartSettingsView: View {
    @State private var apiKey = ""
    @State private var isTesting = false
    @State private var statusMessage: String?
    @State private var isConnected = false
    @State private var isCheckingWalmart = false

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

                Button {
                    Task { await checkWalmartSupport() }
                } label: {
                    HStack {
                        if isCheckingWalmart { ProgressView() }
                        Text(isCheckingWalmart ? "Checking Walmart support…" : "Check Walmart support")
                    }
                }
                .disabled(isCheckingWalmart || !ShareACartKeychain.hasSavedKey)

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
    private func checkWalmartSupport() async {
        isCheckingWalmart = true
        statusMessage = nil
        isConnected = false
        defer { isCheckingWalmart = false }

        do {
            guard let key = try ShareACartKeychain.read(), !key.isEmpty else {
                throw NSError(domain: "ShareACartConnection", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "Save your Share-A-Cart key first."])
            }
            statusMessage = try await ShareACartClient.checkWalmartSupport(apiKey: key)
            isConnected = true
        } catch {
            statusMessage = error.localizedDescription
        }
    }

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
    private static let endpoint = URL(string: "https://share-a-cart.com/mcp")!
    private static let protocolVersion = "2025-03-26"

    static func testConnection(apiKey: String) async throws {
        let session = try await initialize(apiKey: apiKey)
        _ = try await rpc(method: "tools/list", params: [:], id: 2, apiKey: apiKey, session: session)
    }

    /// Performs a real MCP tool discovery and vendor-list call without creating a cart.
    static func checkWalmartSupport(apiKey: String) async throws -> String {
        let session = try await initialize(apiKey: apiKey)
        let listing = try await rpc(method: "tools/list", params: [:], id: 2, apiKey: apiKey, session: session)
        let tools = (listing["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []
        guard let vendorTool = tools.first(where: { ($0["name"] as? String) == "sac_vendor_list" }) else {
            throw connectionError("Share-A-Cart connected, but its vendor-list tool wasn't available.")
        }
        let vendorResult = try await rpc(method: "tools/call",
                                         params: ["name": "sac_vendor_list", "arguments": [:]],
                                         id: 3, apiKey: apiKey, session: session)
        let result = vendorResult["result"] as? [String: Any] ?? [:]
        if result["isError"] as? Bool == true {
            throw connectionError(toolErrorText(result) ?? "Share-A-Cart couldn't list its retailers.")
        }

        let vendorData = structuredToolData(result)
        guard let walmart = findWalmart(in: vendorData) else {
            return "Connected and found \(tools.count) Share-A-Cart tools, but couldn't confirm Walmart in the retailer list. No cart was created."
        }
        let searchable = walmart["searchable"] as? Bool
        let vendorID = (walmart["id"] as? String) ?? (walmart["vendor"] as? String) ?? (walmart["slug"] as? String) ?? "Walmart"
        let searchTool = tools.first(where: { ($0["name"] as? String) == "sac_search_items" })
        let schema = searchTool?["inputSchema"] as? [String: Any]
        let properties = schema?["properties"] as? [String: Any]
        let argumentNames = properties.map { $0.keys.sorted().joined(separator: ", ") } ?? "not supplied"
        if searchable == false {
            return "Walmart is listed (\(vendorID)), but Share-A-Cart currently marks it as not directly searchable. No cart was created."
        }
        return "Walmart is listed as \(vendorID) and appears searchable. Found \(tools.count) tools. Search inputs: \(argumentNames). No products or carts were created."
    }

    private struct Session {
        let id: String?
    }

    private static func initialize(apiKey: String) async throws -> Session {
        let body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": [
                "protocolVersion": protocolVersion,
                "capabilities": [String: Any](),
                "clientInfo": ["name": "LiftHouse", "version": "1.0.0"]
            ]
        ]
        let (json, response) = try await post(body: body, apiKey: apiKey, session: nil, initialized: false)
        try validate(json)
        guard json["result"] is [String: Any] else {
            throw connectionError("Share-A-Cart didn't complete the expected MCP connection handshake.")
        }
        let sessionID = response.value(forHTTPHeaderField: "Mcp-Session-Id")
            ?? response.value(forHTTPHeaderField: "MCP-Session-Id")
        let session = Session(id: sessionID)
        try await sendInitialized(apiKey: apiKey, session: session)
        return session
    }

    private static func sendInitialized(apiKey: String, session: Session) async throws {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \\(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
        if let id = session.id { request.setValue(id, forHTTPHeaderField: "Mcp-Session-Id") }
        let notification: [String: Any] = ["jsonrpc": "2.0", "method": "notifications/initialized"]
        request.httpBody = try JSONSerialization.data(withJSONObject: notification)
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw connectionError("Share-A-Cart didn't accept the MCP initialization notification.")
        }
    }

    private static func rpc(method: String, params: [String: Any], id: Int,
                            apiKey: String, session: Session) async throws -> [String: Any] {
        let body: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
        let (json, _) = try await post(body: body, apiKey: apiKey, session: session, initialized: true)
        try validate(json)
        return json
    }

    private static func post(body: [String: Any], apiKey: String, session: Session?,
                             initialized: Bool) async throws -> ([String: Any], HTTPURLResponse) {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        if initialized {
            request.setValue(protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
            if let id = session?.id { request.setValue(id, forHTTPHeaderField: "Mcp-Session-Id") }
        }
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
        let json = try decodeRPCResponse(data)
        return (json, http)
    }

    private static func decodeRPCResponse(_ data: Data) throws -> [String: Any] {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return json }
        if let text = String(data: data, encoding: .utf8) {
            for line in text.split(separator: "\n") where line.hasPrefix("data:") {
                let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if let parsed = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any] {
                    return parsed
                }
            }
        }
        throw connectionError("Share-A-Cart responded, but LiftHouse couldn't read its MCP response.")
    }

    private static func validate(_ json: [String: Any]) throws {
        if let error = json["error"] as? [String: Any] {
            let message = error["message"] as? String ?? "The server reported a connection error."
            throw connectionError(message)
        }
    }

    private static func structuredToolData(_ result: [String: Any]) -> Any {
        if let structured = result["structuredContent"] { return structured }
        if let content = result["content"] as? [[String: Any]] {
            let texts = content.compactMap { $0["text"] as? String }
            for text in texts {
                if let data = text.data(using: .utf8),
                   let parsed = try? JSONSerialization.jsonObject(with: data) {
                    return parsed
                }
            }
            return texts.joined(separator: "\n")
        }
        return result
    }

    private static func findWalmart(in value: Any) -> [String: Any]? {
        if let rows = value as? [[String: Any]] {
            for row in rows {
                if let found = findWalmart(in: row) { return found }
            }
        } else if let object = value as? [String: Any] {
            let identity = ["id", "vendor", "slug", "name", "displayName", "title"]
                .compactMap { object[$0] as? String }.joined(separator: " ").lowercased()
            if identity.contains("walmart") { return object }
            for child in object.values {
                if let found = findWalmart(in: child) { return found }
            }
        } else if let text = value as? String, let data = text.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) {
            return findWalmart(in: parsed)
        }
        return nil
    }

    private static func toolErrorText(_ result: [String: Any]) -> String? {
        (result["content"] as? [[String: Any]])?
            .compactMap { $0["text"] as? String }.first
    }

    private static func connectionError(_ message: String) -> NSError {
        NSError(domain: "ShareACartConnection", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }
}
