import Foundation
import Observation

// MARK: - Settings

/// Where the Customer app talks to, and which ticket it follows.
///
/// With no ticket the app runs in demo mode (local sample data). Adding a ticket, by scanning the QR
/// code the attendant shows or pasting the link, switches it to live mode.
///
/// The ticket link is the customer's only credential, so treat it like a password. This prototype keeps
/// it in UserDefaults; a production app should store it in the Keychain.
@Observable
final class CustomerSettings {
    var baseURL: String
    /// The text that was scanned or pasted (a full ticket URL, or just the token).
    var ticketLink: String

    init() {
        baseURL = UserDefaults.standard.string(forKey: "valetos.customer.baseURL") ?? "http://localhost:3000"
        ticketLink = UserDefaults.standard.string(forKey: "valetos.customer.ticketLink") ?? ""
    }

    var ticketToken: String? { TicketLink.token(from: ticketLink) }
    var isLive: Bool { ticketToken != nil }

    func save(baseURL: String, ticketLink: String) {
        self.baseURL = baseURL
        self.ticketLink = ticketLink
        UserDefaults.standard.set(baseURL, forKey: "valetos.customer.baseURL")
        UserDefaults.standard.set(ticketLink, forKey: "valetos.customer.ticketLink")
    }

    func clearTicket() {
        ticketLink = ""
        UserDefaults.standard.removeObject(forKey: "valetos.customer.ticketLink")
    }
}

// MARK: - Ticket link parsing

enum TicketLink {
    /// Accepts a full ticket URL (the last path segment is the secret) or the bare token.
    /// Tokens are 32 random bytes in base64url, so anything shorter or with other characters is rejected.
    static func token(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let candidate: String
        if trimmed.contains("/") {
            let path = URLComponents(string: trimmed)?.path ?? trimmed
            candidate = path.split(separator: "/").last.map(String.init) ?? ""
        } else {
            candidate = trimmed
        }

        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        guard candidate.count >= 32, candidate.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return candidate
    }
}

// MARK: - Errors

enum APIError: LocalizedError {
    case notFound
    case message(String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "That ticket wasn't found. It may have expired, or the link is wrong."
        case .message(let text):
            return text
        }
    }
}

// MARK: - Response types (match GET /api/v1/public/tickets/:token)

struct PublicTicketDTO: Decodable {
    struct VehiclePart: Decodable {
        let plate: String
        let plateRegion: String?
        let make: String
        let model: String
        let color: String
    }
    struct AmountPart: Decodable {
        let amountMinor: Int
        let currency: String
    }

    let company: String
    let location: String
    let ticketNumber: String
    let vehicle: VehiclePart
    let operationalStatus: String // CHECKED_IN, AWAITING_PARKING, PARKED, RETRIEVAL_REQUESTED, ...
    let paymentStatus: String // UNPAID, PAID, NOT_REQUIRED, ...
    let retrievalStatus: String? // PENDING, ACCEPTED, READY, COMPLETED, CANCELLED, or nil
    let amountDue: AmountPart? // nil once paid
}

// MARK: - Client (no login: the ticket token is the credential)

struct CustomerAPI {
    let baseURL: String

    func ticket(token: String) async throws -> PublicTicketDTO {
        try decode(await send("GET", "/public/tickets/\(token)"))
    }

    func requestRetrieval(token: String) async throws {
        _ = try await send("POST", "/public/tickets/\(token)/retrieval-requests")
    }

    // MARK: Plumbing

    private func send(_ method: String, _ path: String) async throws -> Data {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/api/v1" + path) else {
            throw APIError.message("The server address isn't a valid URL.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw APIError.message("Couldn't reach the server at \(base). Is the API running and the address correct?")
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.message("Unexpected response from the server.")
        }
        switch http.statusCode {
        case 200..<300:
            return data
        case 404:
            throw APIError.notFound
        case 429:
            throw APIError.message("Too many requests. Wait a moment and try again.")
        default:
            throw APIError.message(Self.serverMessage(data, status: http.statusCode))
        }
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.message("The server's response wasn't what the app expected.")
        }
    }

    private static func serverMessage(_ data: Data, status: Int) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let text = object["message"] as? String, !text.isEmpty { return text }
            if let list = object["message"] as? [String], !list.isEmpty { return list.joined(separator: "\n") }
        }
        return "The server returned an error (\(status))."
    }
}
