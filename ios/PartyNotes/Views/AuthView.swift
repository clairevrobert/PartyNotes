import SwiftUI

/// Email and password sign-in and sign-up (CONTRACTS section 5). Sign-up also asks for a display
/// name and a unique username. No password reset and no email verification in this tier.
struct AuthView: View {
    @EnvironmentObject var session: SessionModel
    @State private var signingUp = true
    @State private var email = ""
    @State private var password = ""
    @State private var displayName = ""
    @State private var username = ""

    private var ready: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && password.count >= 6
            && (!signingUp || (!displayName.trimmingCharacters(in: .whitespaces).isEmpty && !username.isEmpty))
    }

    var body: some View {
        Form {
            Section {
                // A message belongs to the mode it was shown in, so switching modes clears it.
                Picker("Mode", selection: $signingUp) {
                    Text("Sign up").tag(true)
                    Text("Sign in").tag(false)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("authMode")
                .nightRow()
            }
            Section {
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("authEmail").nightRow()
                SecureField("Password (6 or more characters)", text: $password)
                    .accessibilityIdentifier("authPassword").nightRow()
                if signingUp {
                    TextField("Display name", text: $displayName)
                        .accessibilityIdentifier("authDisplayName").nightRow()
                    TextField("Username", text: $username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("authUsername").nightRow()
                }
            } footer: {
                Text(signingUp
                     ? "Your username is unique and is how friends find you: 3 to 20 lowercase letters, numbers, or underscores. Your email stays private."
                     : "Welcome back.")
            }
            if let message = session.errorMessage {
                Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow()
                    .accessibilityIdentifier("authError")
            }
            Button(signingUp ? "Create account" : "Sign in") {
                Task {
                    if signingUp { await session.signUp(email: email, password: password, displayName: displayName, username: username) }
                    else { await session.signIn(email: email, password: password) }
                }
            }
            .disabled(!ready || session.busy)
            .buttonStyle(NeonButtonStyle())
            .plainRow()
            .accessibilityIdentifier("authSubmit")
        }
        .nightScreen()
        .navigationTitle("PartyNotes")
        .onChange(of: signingUp) { _, _ in session.errorMessage = nil }
    }
}

/// Shown when an account exists but has no username yet (new sign-up where the name was taken,
/// or an account made before usernames). The rest of the app is blocked until one is claimed.
struct UsernameGateView: View {
    @EnvironmentObject var session: SessionModel
    @State private var username = ""

    var body: some View {
        Form {
            Section {
                TextField("Username", text: $username)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("gateUsername").nightRow()
            } header: { Text("Pick a username") } footer: {
                Text("Friends find you by this. 3 to 20 lowercase letters, numbers, or underscores. Each username is used by one person.")
            }
            if let message = session.errorMessage {
                Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow()
                    .accessibilityIdentifier("gateError")
            }
            Button("Continue") { Task { await session.claimUsername(username) } }
                .disabled(username.isEmpty || session.busy)
                .buttonStyle(NeonButtonStyle()).plainRow()
                .accessibilityIdentifier("gateSubmit")
            Button("Sign out") { session.signOut() }
                .buttonStyle(GhostButtonStyle(color: Theme.cyan)).plainRow()
        }
        .nightScreen()
        .navigationTitle("Almost there")
    }
}
