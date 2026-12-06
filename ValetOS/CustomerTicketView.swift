import SwiftUI

/// C-03 Digital ticket / QR, C-04 Vehicle details (customer app)
struct CustomerTicketView: View {
    @Environment(CustomerSession.self) private var session
    @State private var showProgress = false
    @State private var isRequesting = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                ticketCard
                detailsCard
                paymentCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color.appBackground)
        .navigationTitle("Digital ticket")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showProgress) {
            CustomerProgressView()
        }
        .alert(
            "Couldn't request your vehicle",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            ),
            actions: { Button("OK", role: .cancel) {} },
            message: { Text(errorMessage ?? "") }
        )
        .safeAreaInset(edge: .bottom) {
            actionArea
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(Color.white.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Divider() }
        }
    }

    // MARK: Pieces

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(session.companyName)
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text(session.locationName)
                .font(.subheadline)
                .foregroundStyle(Color(hex: 0xD5DDEA))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.brandNavy, in: RoundedRectangle(cornerRadius: 16))
    }

    private var ticketCard: some View {
        VStack(spacing: 12) {
            StatusChip(session.status.chip)
            Text(session.ticketNumber)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.brandNavy)
            QRCodeView(payload: session.qrPayload, name: session.ticketNumber)
                .frame(width: 148, height: 148)
            Text("Show this to the attendant when you pick up.")
                .font(.footnote)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 20)
    }

    // The ticket never shows phone, email or internal notes (spec section 10).
    private var detailsCard: some View {
        VStack(spacing: 0) {
            InfoRow(label: "Vehicle", value: session.vehicle.title)
            Divider()
            InfoRow(label: "Plate", value: session.vehicle.plateLine)
        }
        .padding(.horizontal, 16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.hairline))
    }

    private var paymentCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Amount due").font(.footnote).foregroundStyle(Color.inkSecondary)
                Text(session.amountDue).font(.title3.weight(.bold)).foregroundStyle(Color.brandNavy)
            }
            Spacer()
            StatusChip(session.payment.chip)
        }
        .card(padding: 16)
    }

    @ViewBuilder
    private var actionArea: some View {
        switch session.status {
        case .awaitingParking:
            Text("Your vehicle is being parked. You can request it once it's parked.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 56)
        case .parked:
            Button {
                Task {
                    isRequesting = true
                    defer { isRequesting = false }
                    do {
                        // Live mode sends the request to the server and only then shows progress.
                        try await session.requestRetrieval()
                        showProgress = true
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            } label: {
                if isRequesting { ProgressView().tint(.white) } else { Text("Request my vehicle") }
            }
            .buttonStyle(PrimaryButtonStyle(fill: .brandTeal))
            .disabled(isRequesting)
        case .retrievalRequested, .retrieving, .readyForPickup:
            Button("View retrieval progress") { showProgress = true }
                .buttonStyle(PrimaryButtonStyle(fill: .brandTeal))
        case .cancelled:
            Text("This ticket was cancelled. Ask the attendant if you need help.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 56)
        case .completed:
            Text("All done. Thanks for using \(session.companyName).")
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: 56)
        }
    }
}
