import Foundation
import SwiftUI
import Combine
import FirebaseAuth

/// Who is signed in, and which screen to show: sign in or sign up, pick a username, or the app.
@MainActor
final class SessionModel: ObservableObject {
    enum State { case loading, signedOut, needsUsername(AccountInfo), ready(AppModel) }

    @Published private(set) var state: State = .loading
    @Published var errorMessage: String?
    @Published private(set) var busy = false

    func start() async {
        guard case .loading = state else { return }
        #if DEBUG
        // UI tests pass this flag so each run starts signed out.
        if ProcessInfo.processInfo.arguments.contains("-uiTestFreshUser") { AccountStore.signOut() }
        #endif
        guard let user = Auth.auth().currentUser else { state = .signedOut; return }
        // Anonymous accounts from before email sign-in are not supported any more (Claire, Dec 1).
        if user.isAnonymous { AccountStore.signOut(); state = .signedOut; return }
        await enter(uid: user.uid)
    }

    func signIn(email: String, password: String) async {
        await run { try await AccountStore.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password) }
    }

    func signUp(email: String, password: String, displayName: String, username: String) async {
        await run {
            try await AccountStore.signUp(email: email.trimmingCharacters(in: .whitespaces), password: password,
                                          displayName: displayName, username: username)
        }
    }

    /// The pick-a-username screen, and renaming from Settings.
    func claimUsername(_ raw: String) async {
        let uid: String, old: String?
        switch state {
        case .needsUsername(let a): uid = a.uid; old = nil
        case .ready(let m): uid = m.uid; old = m.account.username
        default: return
        }
        busy = true; defer { busy = false }
        do {
            try await AccountStore.claimUsername(uid: uid, username: raw, releasing: old)
            errorMessage = nil
            if case .ready(let m) = state { m.account.username = raw.trimmingCharacters(in: .whitespaces).lowercased() }
            else { await enter(uid: uid) }
        } catch { errorMessage = AccountStore.message(for: error) }
    }

    func signOut() {
        AccountStore.signOut()
        errorMessage = nil
        state = .signedOut
    }

    private func run(_ work: () async throws -> AccountInfo) async {
        busy = true; defer { busy = false }
        do {
            let info = try await work()
            errorMessage = info.username == nil
                ? "Your account is ready, but that username is taken or not allowed. Pick another." : nil
            await route(info)
        } catch { errorMessage = AccountStore.message(for: error) }
    }

    private func enter(uid: String) async {
        do { await route(try await AccountStore.loadAccount(uid: uid)) }
        catch {
            AccountStore.signOut()
            errorMessage = "Could not load your account: \(error.localizedDescription)"
            state = .signedOut
        }
    }

    private func route(_ info: AccountInfo) async {
        guard info.username != nil else { state = .needsUsername(info); return }
        let model = AppModel(store: FirestorePartyStore(uid: info.uid), uid: info.uid, account: info)
        state = .ready(model)
        await model.load()
    }
}
