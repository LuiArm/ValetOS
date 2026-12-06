import SwiftUI

/// C-02 Home and active tickets (customer app)
struct CustomerHomeView: View {
    @Environment(CustomerSession.self) private var session
    @State private var showAddTicket = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ValetOS")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xB8C4D8))
                        Text("Your tickets")
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(.white)
                        if !session.isLive {
                            Text("Demo mode. Add your ticket to connect.")
                                .font(.footnote)
                                .foregroundStyle(Color(hex: 0xD5DDEA))
                        }
                    }
                    Spacer()
                    Button {
                        showAddTicket = true
                    } label: {
                        Image(systemName: session.isLive ? "gearshape" : "plus")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.15), in: Circle())
                    }
                    .accessibilityLabel(session.isLive ? "Ticket settings" : "Add ticket")
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .background(Color.brandNavy.ignoresSafeArea(edges: .top))

                if let problem = session.connectionProblem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(Tone.amber.fg)
                        .padding(.horizontal, 20)
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle("Active")
                        .padding(.horizontal, 20)

                    if session.hasLoaded {
                        NavigationLink {
                            CustomerTicketView()
                        } label: {
                            ticketRow
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 20)
                    } else {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Loading your ticket…")
                                .font(.subheadline)
                                .foregroundStyle(Color.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(padding: 16)
                        .padding(.horizontal, 20)
                    }
                }

                // Sample history is demo-only; the server has no customer history yet.
                if !session.isLive {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle("History")
                            .padding(.horizontal, 20)

                        VehicleRow(
                            title: "Elm Street Garage",
                            subtitle: "V-2026-000871 · Silver Subaru Outback",
                            chip: ChipSpec(text: "Completed", icon: "flag.checkered", tone: .gray)
                        )
                        .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(Color.appBackground)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAddTicket) {
            AddTicketView()
        }
    }

    private var ticketRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.companyName)
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
                Text(session.vehicle.title)
                    .font(.headline)
                    .foregroundStyle(Color.brandNavy)
                Text(session.ticketNumber)
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
                StatusChip(session.status.chip)
                    .padding(.top, 4)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.inkSecondary)
                .accessibilityHidden(true)
        }
        .card(padding: 16)
    }
}
