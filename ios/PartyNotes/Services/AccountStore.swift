import Foundation
import FirebaseAuth
import FirebaseFirestore
import FriendsKit
import NightKit

/// The signed-in person's public profile (users/{uid}). Never holds the email, weight or sex.
struct AccountInfo: Equatable {
    var uid: String
    var displayName: String
    var username: String?
}

enum AccountError: LocalizedError {
    case invalidUsername(UsernameError)
    case usernameTaken
    case missingDisplayName

    var errorDescription: String? {
        switch self {
        case .invalidUsername(.tooShort): return "A username needs at least 3 characters."
        case .invalidUsername(.tooLong): return "A username can be at most 20 characters."
        case .invalidUsername(.badCharacter): return "Use only lowercase letters, numbers, and underscores."
        case .usernameTaken: return "That username is taken, or is not allowed. Try another."
        case .missingDisplayName: return "Enter a display name."
        }
    }
}

extension AccountStore {
    /// Plain-words text for what Firebase Auth returns (weak password, email taken, wrong password...).
    /// Anything unrecognized falls back to Firebase's own description.
    static func message(for error: Error) -> String {
        let ns = error as NSError
        guard ns.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: ns.code) else {
            return error.localizedDescription
        }
        switch code {
        case .weakPassword: return "That password is too weak. Use at least 6 characters."
        case .emailAlreadyInUse: return "That email already has an account. Try signing in."
        case .invalidEmail: return "That email address doesn't look right."
        case .wrongPassword, .invalidCredential, .userNotFound: return "Wrong email or password."
        case .userDisabled: return "This account has been disabled."
        case .networkError: return "No connection. Check your network and try again."
        case .tooManyRequests: return "Too many tries. Wait a moment and try again."
        default: return error.localizedDescription
        }
    }
}

/// Email and password sign-in plus the username registry (CONTRACTS section 5 and section 3, "Stretch 1").
/// The email stays in Firebase Auth. Only displayName and username go into Firestore.
enum AccountStore {
    /// Creates the account, saves the display name, then claims the username. If the claim fails
    /// the account still exists and the returned `username` is nil; the app shows the pick-a-username screen.
    static func signUp(email: String, password: String, displayName: String, username raw: String) async throws -> AccountInfo {
        let username = Username.normalize(raw)
        if let problem = Username.validate(username) { throw AccountError.invalidUsername(problem) }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw AccountError.missingDisplayName }
        let user = try await Auth.auth().createUser(withEmail: email, password: password).user
        try await Firestore.firestore().collection("users").document(user.uid)
            .setData(["displayName": name, "createdAt": Timestamp(date: Date())], merge: true)
        UserDefaults.standard.set(name, forKey: "displayName")
        try? await claimUsername(uid: user.uid, username: username, releasing: nil)
        return try await loadAccount(uid: user.uid)
    }

    static func signIn(email: String, password: String) async throws -> AccountInfo {
        let user = try await Auth.auth().signIn(withEmail: email, password: password).user
        let info = try await loadAccount(uid: user.uid)
        if !info.displayName.isEmpty { UserDefaults.standard.set(info.displayName, forKey: "displayName") }
        return info
    }

    static func signOut() { try? Auth.auth().signOut() }

    static func loadAccount(uid: String) async throws -> AccountInfo {
        let d = try await Firestore.firestore().collection("users").document(uid).getDocument().data() ?? [:]
        return AccountInfo(uid: uid, displayName: d["displayName"] as? String ?? "", username: d["username"] as? String)
    }

    /// Claims a name (and frees `old` when renaming) in ONE batch. A taken name shows up as permission denied.
    static func claimUsername(uid: String, username raw: String, releasing old: String?) async throws {
        let username = Username.normalize(raw)
        if let problem = Username.validate(username) { throw AccountError.invalidUsername(problem) }
        do {
            try await BatchWriter.commit(Username.claimWrites(uid: uid, username: username, releasing: old))
        } catch where BatchWriter.isPermissionDenied(error) {
            throw AccountError.usernameTaken
        }
    }
}
