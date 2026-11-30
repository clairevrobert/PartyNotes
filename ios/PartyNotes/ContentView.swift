import SwiftUI
import FirebaseAuth

/// Phase 0 placeholder: proves the app signs in against the Auth emulator.
struct ContentView: View {
    @State private var status = "Signing in…"

    var body: some View {
        VStack(spacing: 12) {
            Text("PartyNotes").font(.title.bold())
            Text(status)
                .font(.footnote.monospaced())
                .accessibilityIdentifier("authStatus")
        }
        .padding()
        .task { await signIn() }
    }

    private func signIn() async {
        do {
            let result = try await Auth.auth().signInAnonymously()
            status = "Signed in (emulator): \(result.user.uid)"
        } catch {
            status = "Sign-in failed: \(error.localizedDescription)"
        }
    }
}

#Preview {
    ContentView()
}
