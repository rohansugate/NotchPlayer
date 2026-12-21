import Foundation
import CryptoKit
import IOKit

enum DeviceID {
    /// Anonymous, stable per Mac: the platform UUID. Same idea as the real app's
    /// hardware-derived id, and it never leaves the machine except to our stub.
    static var current: String {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let value = IORegistryEntryCreateCFProperty(
                service,
                "IOPlatformUUID" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? String {
                return value
            }
        }
        return Host.current().localizedName ?? "unknown-device"
    }
}

struct APIEnvelope: Decodable {
    let payload: String
    let signature: String
}

struct UpdateFeed: Decodable {
    let version: String
    let build: Int?
    let url: String?
    let size: Int?
    let sha256: String?
    let minimumSystem: String?
}

@MainActor
final class APIClient: ObservableObject {
    @Published private(set) var status: String = "Not checked"

    private let settings: AppSettings

    init(settings: AppSettings) {
        self.settings = settings
    }

    private var base: URL {
        URL(string: settings.apiBase) ?? URL(string: "http://127.0.0.1:8787")!
    }

    func check(device: String = DeviceID.current) async throws -> APIEnvelope {
        try await post("api/check", body: ["device": device, "kind": "mac", "code": ""])
    }

    func activate(code: String, device: String = DeviceID.current) async throws -> APIEnvelope {
        try await post("api/activate", body: ["device": device, "kind": "mac", "code": code])
    }

    func publicKey() async throws -> Data {
        let data = try await get("api/pubkey")
        struct Payload: Decodable { let publicKey: String }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard let raw = Data(base64Encoded: payload.publicKey) else {
            throw URLError(.cannotParseResponse)
        }
        return raw
    }

    func feed() async throws -> UpdateFeed {
        let data = try await get("update.json")
        return try JSONDecoder().decode(UpdateFeed.self, from: data)
    }

    /// Non-blocking smoke test used at launch and from the General pane.
    func smokeCheck() async {
        do {
            let feed = try await feed()
            let envelope = try await check()
            let key = try await publicKey()
            let signature = Data(base64Encoded: envelope.signature) ?? Data()
            let payload = Data(base64Encoded: envelope.payload) ?? Data()
            let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: key)
            let valid = publicKey.isValidSignature(signature, for: payload)
            status = "Stub \(feed.version) · signature \(valid ? "valid" : "invalid")"
        } catch {
            status = "Stub unreachable — \(error.localizedDescription)"
        }
    }

    // MARK: - Transport

    private func get(_ path: String) async throws -> Data {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.timeoutInterval = 8
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private func post(_ path: String, body: [String: String]) async throws -> APIEnvelope {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.timeoutInterval = 8
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(APIEnvelope.self, from: data)
    }
}
