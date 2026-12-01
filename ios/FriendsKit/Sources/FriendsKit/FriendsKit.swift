import Foundation
import BACKit
import NightKit

// Stretch 1 logic (docs/CONTRACTS.md section 3, "Stretch 1"). Pure code: no Firebase, no network.
// Functions return NightKit.FirestoreWrite lists; the app sends one list as ONE atomic batch.

// MARK: usernames

public enum UsernameError: Error, Equatable { case tooShort, tooLong, badCharacter }

public enum Username {
    public static let minLength = 3
    public static let maxLength = 20

    /// What the user typed, trimmed and lowercased (the registry stores lowercase).
    public static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// nil when valid: 3 to 20 characters from a-z 0-9 _ (the rules check the same pattern).
    public static func validate(_ raw: String) -> UsernameError? {
        if raw.count < minLength { return .tooShort }
        if raw.count > maxLength { return .tooLong }
        let ok = raw.unicodeScalars.allSatisfy {
            ($0.value >= 97 && $0.value <= 122) || ($0.value >= 48 && $0.value <= 57) || $0 == "_"
        }
        return ok ? nil : .badCharacter
    }

    /// Claim `username` and set it on the profile in one batch. When renaming, the old registry
    /// document is deleted in the same list, which frees the old name at once. Asking for the
    /// name you already have writes nothing.
    public static func claimWrites(uid: String, username: String, releasing old: String?) -> [FirestoreWrite] {
        if old == username { return [] }
        var writes: [FirestoreWrite] = []
        if let old { writes.append(FirestoreWrite(path: "usernames/\(old)", op: .delete)) }
        writes.append(FirestoreWrite(path: "usernames/\(username)", op: .create,
                                     fields: ["uid": .string(uid), "createdAt": .serverTimestamp]))
        writes.append(FirestoreWrite(path: "users/\(uid)", op: .merge, fields: ["username": .string(username)]))
        return writes
    }
}

// MARK: friends

public enum Friends {
    /// Both uids sorted ascending, joined with "_".
    public static func pairId(_ a: String, _ b: String) -> String { a < b ? "\(a)_\(b)" : "\(b)_\(a)" }

    public static func requestWrite(from: String, to: String) -> FirestoreWrite {
        FirestoreWrite(path: "users/\(to)/friendRequests/\(from)", op: .set,
                       fields: ["fromUid": .string(from), "createdAt": .serverTimestamp])
    }

    /// Accept `other`'s request. If I had also sent them a request, it is cleared in the same list.
    public static func acceptWrites(me: String, other: String, theyAlsoSentMe: Bool) -> [FirestoreWrite] {
        var writes = [
            FirestoreWrite(path: "friendships/\(pairId(me, other))", op: .set,
                           fields: ["uids": .stringArray([me, other].sorted()), "createdAt": .serverTimestamp]),
            FirestoreWrite(path: "users/\(me)/friendRequests/\(other)", op: .delete),
        ]
        if theyAlsoSentMe {
            writes.append(FirestoreWrite(path: "users/\(other)/friendRequests/\(me)", op: .delete))
        }
        return writes
    }

    public static func declineWrite(me: String, from: String) -> FirestoreWrite {
        FirestoreWrite(path: "users/\(me)/friendRequests/\(from)", op: .delete)
    }
    public static func cancelWrite(me: String, to: String) -> FirestoreWrite {
        FirestoreWrite(path: "users/\(to)/friendRequests/\(me)", op: .delete)
    }
    public static func unfriendWrite(_ a: String, _ b: String) -> FirestoreWrite {
        FirestoreWrite(path: "friendships/\(pairId(a, b))", op: .delete)
    }

    /// What to do when `me` taps "Add friend" for `other`.
    public enum AddAction: Equatable { case sendRequest, acceptTheirRequest, alreadyFriends, cannotAddSelf }

    /// Crossing requests count as an accept (CONTRACTS): if `other` already asked me, accept.
    public static func addAction(me: String, other: String, friends: Set<String>,
                                 incomingFrom: Set<String>) -> AddAction {
        if me == other { return .cannotAddSelf }
        if friends.contains(other) { return .alreadyFriends }
        if incomingFrom.contains(other) { return .acceptTheirRequest }
        return .sendRequest
    }
}

// MARK: invites

public enum Invites {
    /// `circleName` rides along when the circle has one (the rules check it matches the circle).
    public static func inviteWrite(from: String, to: String, circleId: String, circleName: String? = nil) -> FirestoreWrite {
        var fields: [String: FieldValue] = ["fromUid": .string(from), "createdAt": .serverTimestamp]
        if let circleName { fields["circleName"] = .string(circleName) }
        return FirestoreWrite(path: "users/\(to)/invites/\(circleId)", op: .set, fields: fields)
    }
    public static func deleteWrite(me: String, circleId: String) -> FirestoreWrite {
        FirestoreWrite(path: "users/\(me)/invites/\(circleId)", op: .delete)
    }
}

// MARK: night summaries

public struct SummaryDrink: Equatable {
    public var time: Date
    public var grams: Double
    public init(time: Date, grams: Double) { self.time = time; self.grams = grams }
}

public enum NightSummaries {
    /// The highest level the night reached. BAC only rises when a drink is added, so the peak is
    /// the largest value right after one of the drinks (BACKit applies the decay between them).
    /// Zero-gram drinks never raise it. A bad weight returns sober; the app never has one.
    public static func peakLabel(weightLbs: Double, sex: Sex, drinks: [SummaryDrink]) -> BACLabel {
        let events = drinks.filter { $0.grams > 0 }.map { DrinkEvent(time: $0.time, grams: $0.grams) }
        var peak = 0.0
        for e in events {
            guard let est = try? BACKit.estimate(weightLbs: weightLbs, sex: sex, drinks: events, now: e.time) else {
                return .sober
            }
            peak = max(peak, est.bac)
        }
        return BACKit.label(for: peak)
    }

    /// users/{uid}/history/{nightId}: exactly startedAt, endedAt, peakLabel. No BAC number, drinks,
    /// grams, circles, weight, sex or email.
    public static func historyWrite(uid: String, nightId: String, startedAt: Date, endedAt: Date,
                                    peak: BACLabel) -> FirestoreWrite {
        FirestoreWrite(path: "users/\(uid)/history/\(nightId)", op: .set,
                       fields: ["startedAt": .timestamp(startedAt), "endedAt": .timestamp(endedAt),
                                "peakLabel": .string(peak.rawValue)])
    }

    /// Ended nights that have no summary yet (written on the first app open after this tier).
    public static func missing(endedNightIds: [String], existing: Set<String>) -> [String] {
        endedNightIds.filter { !existing.contains($0) }
    }
}
