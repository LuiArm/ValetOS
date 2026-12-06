import SwiftUI
import Observation

// MARK: - Domain types (customer's view of a parking session)

struct Vehicle {
    var plate: String
    var region: String
    var make: String
    var model: String
    var color: String

    var title: String { "\(color) \(make) \(model)" }
    var plateLine: String { "\(region) \(plate)" }

    static let sample = Vehicle(plate: "ABC123", region: "NH", make: "Honda", model: "Accord", color: "Black")
}

/// Operational status. Kept separate from payment status (spec principle 2).
enum OperationalStatus {
    case awaitingParking, parked, retrievalRequested, retrieving, readyForPickup, completed, cancelled

    var chip: ChipSpec {
        switch self {
        case .awaitingParking: return ChipSpec(text: "Being parked", icon: "clock", tone: .amber)
        case .parked: return ChipSpec(text: "Parked", icon: "checkmark.circle", tone: .green)
        case .retrievalRequested: return ChipSpec(text: "Retrieval requested", icon: "arrow.down.to.line", tone: .blue)
        case .retrieving: return ChipSpec(text: "Retrieving", icon: "arrow.right", tone: .amber)
        case .readyForPickup: return ChipSpec(text: "Ready for pickup", icon: "checkmark.circle", tone: .green)
        case .completed: return ChipSpec(text: "Completed", icon: "flag.checkered", tone: .gray)
        case .cancelled: return ChipSpec(text: "Cancelled", icon: "xmark", tone: .gray)
        }
    }

    /// Maps the server's operationalStatus value.
    init?(server: String) {
        switch server {
        case "CHECKED_IN", "AWAITING_PARKING": self = .awaitingParking
        case "PARKED": self = .parked
        case "RETRIEVAL_REQUESTED": self = .retrievalRequested
        case "RETRIEVING": self = .retrieving
        case "READY_FOR_PICKUP": self = .readyForPickup
        case "COMPLETED": self = .completed
        case "CANCELLED": self = .cancelled
        default: return nil
        }
    }
}

enum PaymentStatus {
    case unpaid, paid, notRequired

    var chip: ChipSpec {
        switch self {
        case .unpaid: return ChipSpec(text: "Unpaid", icon: "creditcard", tone: .amber)
        case .paid: return ChipSpec(text: "Paid", icon: "checkmark", tone: .green)
        case .notRequired: return ChipSpec(text: "No payment due", icon: "checkmark", tone: .gray)
        }
    }
}

// MARK: - Session

/// The customer's one active ticket.
///
/// Two modes:
/// - Live: a ticket link is saved (`settings.isLive`). The app reads the ticket from the server
///   (GET /public/tickets/:token), asks for the car with POST .../retrieval-requests, and polls every
///   few seconds so the attendant's actions show up here.
/// - Demo: no ticket. Local sample data, with `advanceDemo()` standing in for the attendant.
@Observable
final class CustomerSession {
    var status: OperationalStatus = .parked
    var payment: PaymentStatus = .unpaid
    var retrievalAccepted = false

    var vehicle = Vehicle.sample
    var ticketNumber = "V-2026-001234"
    var companyName = "Granite State Valet"
    var locationName = "Elm Street Garage"
    var amountDue = "$18.00"

    var settings = CustomerSettings()
    /// False in live mode until the first response arrives, so sample data never flashes on screen.
    var hasLoaded = true
    /// Set when the last refresh failed (for example the server is unreachable). Cleared on success.
    var connectionProblem: String?

    var isLive: Bool { settings.isLive }

    init() {
        hasLoaded = !settings.isLive
    }

    private var api: CustomerAPI { CustomerAPI(baseURL: settings.baseURL) }

    /// What the ticket QR code encodes: the real ticket link in live mode.
    var qrPayload: String {
        let link = settings.ticketLink.trimmingCharacters(in: .whitespacesAndNewlines)
        return isLive ? link : "valetos://ticket/\(ticketNumber)"
    }

    // MARK: Server

    /// GET /public/tickets/:token
    @MainActor
    func refresh() async throws {
        guard let token = settings.ticketToken else { return }
        let dto = try await api.ticket(token: token)
        apply(dto)
    }

    /// Reads the ticket every few seconds while the app is open. Stops when the ticket reaches a final
    /// state, or when the server says the ticket doesn't exist (expired or revoked).
    @MainActor
    func poll() async {
        guard isLive else { return }
        while !Task.isCancelled {
            do {
                try await refresh()
                connectionProblem = nil
            } catch APIError.notFound {
                connectionProblem = APIError.notFound.localizedDescription
                hasLoaded = true
                return
            } catch {
                if !Task.isCancelled { connectionProblem = error.localizedDescription }
            }
            if status == .completed || status == .cancelled { return }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    /// Checks the ticket with the server, and only then saves it.
    @MainActor
    func addTicket(baseURL: String, link: String) async throws {
        guard let token = TicketLink.token(from: link) else {
            throw APIError.message("That doesn't look like a ticket link. Scan the QR code on the attendant's phone, or paste the full link.")
        }
        let dto = try await CustomerAPI(baseURL: baseURL).ticket(token: token)
        settings.save(baseURL: baseURL, ticketLink: link)
        connectionProblem = nil
        apply(dto)
    }

    func removeTicket() {
        settings.clearTicket()
        connectionProblem = nil
        reset()
        vehicle = Vehicle.sample
        ticketNumber = "V-2026-001234"
        companyName = "Granite State Valet"
        locationName = "Elm Street Garage"
        amountDue = "$18.00"
        hasLoaded = true
    }

    private func apply(_ dto: PublicTicketDTO) {
        companyName = dto.company
        locationName = dto.location
        ticketNumber = dto.ticketNumber
        vehicle = Vehicle(
            plate: dto.vehicle.plate,
            region: dto.vehicle.plateRegion ?? "",
            make: dto.vehicle.make,
            model: dto.vehicle.model,
            color: dto.vehicle.color
        )
        if let mapped = OperationalStatus(server: dto.operationalStatus) {
            status = mapped
        }
        retrievalAccepted = ["ACCEPTED", "READY", "COMPLETED"].contains(dto.retrievalStatus ?? "")

        switch dto.paymentStatus {
        case "PAID": payment = .paid
        case "NOT_REQUIRED": payment = .notRequired
        default: payment = .unpaid
        }
        // The server stops sending an amount once paid, so keep the last one we showed.
        if let due = dto.amountDue {
            amountDue = Self.format(minor: due.amountMinor, currency: due.currency)
        }
        hasLoaded = true
    }

    private static func format(minor: Int, currency: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.string(from: NSNumber(value: Double(minor) / 100)) ?? "\(minor)"
    }

    // MARK: Actions

    /// Live: POST /public/tickets/:token/retrieval-requests, then read the ticket again.
    /// If another device already requested the car, the server answers 409 and we show the real state.
    @MainActor
    func requestRetrieval() async throws {
        if let token = settings.ticketToken {
            do {
                try await api.requestRetrieval(token: token)
            } catch {
                try? await refresh()
                // Already requested (for example from another device): show the real state instead of an error.
                if status != .parked { return }
                throw error
            }
            try await refresh()
            return
        }
        guard status == .parked else { return }
        retrievalAccepted = false
        status = .retrievalRequested
    }

    /// Demo only. In live mode the attendant records payment, so the button isn't shown.
    func pay() {
        payment = .paid
    }

    func reset() {
        status = .parked
        payment = .unpaid
        retrievalAccepted = false
    }

    // MARK: Demo stand-in for the attendant app (offline demo mode only)

    var demoTitle: String? {
        guard !isLive else { return nil }
        switch status {
        case .awaitingParking, .parked, .cancelled: return nil
        case .retrievalRequested: return retrievalAccepted ? "Demo: attendant starts retrieving" : "Demo: attendant accepts request"
        case .retrieving: return "Demo: attendant marks ready for pickup"
        case .readyForPickup: return "Demo: attendant completes handoff"
        case .completed: return "Demo: start over"
        }
    }

    func advanceDemo() {
        switch status {
        case .awaitingParking, .parked, .cancelled:
            break
        case .retrievalRequested:
            if retrievalAccepted {
                status = .retrieving
            } else {
                retrievalAccepted = true
            }
        case .retrieving:
            status = .readyForPickup
        case .readyForPickup:
            status = .completed
        case .completed:
            reset()
        }
    }
}
