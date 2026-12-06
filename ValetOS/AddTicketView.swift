import SwiftUI

/// Adds a ticket by scanning the attendant's QR code or pasting the ticket link.
/// The link is checked with the server before it is saved.
struct AddTicketView: View {
    @Environment(CustomerSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var baseURL = ""
    @State private var link = ""
    @State private var showScanner = false
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var canAdd: Bool {
        !isWorking && TicketLink.token(from: link) != nil && !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("http://localhost:3000", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Server")
                } footer: {
                    Text("The simulator can use localhost. On a real phone, use your computer's network address.")
                }

                Section {
                    Button {
                        showScanner = true
                    } label: {
                        Label("Scan ticket QR code", systemImage: "qrcode.viewfinder")
                    }
                    TextField("Or paste the ticket link", text: $link, axis: .vertical)
                        .lineLimit(1...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Ticket")
                } footer: {
                    Text("The attendant's app shows this QR code after check-in.")
                }

                Section {
                    Button {
                        add()
                    } label: {
                        HStack {
                            Text("Add ticket")
                            if isWorking { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(!canAdd)
                }

                if session.isLive {
                    Section {
                        Button("Remove ticket and use demo", role: .destructive) {
                            session.removeTicket()
                            dismiss()
                        }
                    } footer: {
                        Text("Following \(session.ticketNumber). Removing it only affects this phone.")
                    }
                }
            }
            .navigationTitle("Add ticket")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showScanner) {
                ZStack(alignment: .topTrailing) {
                    QRScannerView { code in
                        link = code
                        showScanner = false
                    }
                    .ignoresSafeArea()

                    Button("Cancel") { showScanner = false }
                        .buttonStyle(.borderedProminent)
                        .tint(.black.opacity(0.6))
                        .padding()
                }
            }
            .alert(
                "Couldn't add the ticket",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                ),
                actions: { Button("OK", role: .cancel) {} },
                message: { Text(errorMessage ?? "") }
            )
            .onAppear {
                baseURL = session.settings.baseURL
            }
        }
    }

    private func add() {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await session.addTicket(baseURL: baseURL, link: link)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
