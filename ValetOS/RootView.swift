import SwiftUI

struct RootView: View {
    @State private var session = CustomerSession()

    var body: some View {
        NavigationStack {
            CustomerHomeView()
        }
        .tint(Color.brandTeal)
        .environment(session)
        // Live mode: read the ticket every few seconds so the attendant's actions show up here.
        // The task restarts whenever the saved ticket changes and is cancelled with the app.
        .task(id: session.settings.ticketLink) {
            await session.poll()
        }
    }
}
