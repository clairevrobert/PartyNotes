import Foundation
import BACKit
import NightKit

// STUBS for the red run: every function compiles and returns a wrong placeholder, so the tests
// fail on assertions. Replaced by the real code in the next commit.

public enum UsernameError: Error, Equatable { case tooShort, tooLong, badCharacter }

public enum Username {
    public static func normalize(_ raw: String) -> String { raw }
    public static func validate(_ raw: String) -> UsernameError? { nil }
    public static func claimWrites(uid: String, username: String, releasing old: String?) -> [FirestoreWrite] { [] }
}

public enum Friends {
    public static func pairId(_ a: String, _ b: String) -> String { "" }
    public static func requestWrite(from: String, to: String) -> FirestoreWrite {
        FirestoreWrite(path: "", op: .set)
    }
    public static func acceptWrites(me: String, other: String, theyAlsoSentMe: Bool) -> [FirestoreWrite] { [] }
    public static func declineWrite(me: String, from: String) -> FirestoreWrite { FirestoreWrite(path: "", op: .set) }
    public static func cancelWrite(me: String, to: String) -> FirestoreWrite { FirestoreWrite(path: "", op: .set) }
    public static func unfriendWrite(_ a: String, _ b: String) -> FirestoreWrite { FirestoreWrite(path: "", op: .set) }
    /// What to do when `me` taps "Add friend" for `other`.
    public enum AddAction: Equatable { case sendRequest, acceptTheirRequest, alreadyFriends, cannotAddSelf }
    public static func addAction(me: String, other: String, friends: Set<String>, incomingFrom: Set<String>) -> AddAction {
        .sendRequest
    }
}

public enum Invites {
    public static func inviteWrite(from: String, to: String, circleId: String) -> FirestoreWrite {
        FirestoreWrite(path: "", op: .set)
    }
    public static func deleteWrite(me: String, circleId: String) -> FirestoreWrite { FirestoreWrite(path: "", op: .set) }
}

public struct SummaryDrink: Equatable {
    public var time: Date
    public var grams: Double
    public init(time: Date, grams: Double) { self.time = time; self.grams = grams }
}

public enum NightSummaries {
    public static func peakLabel(weightLbs: Double, sex: Sex, drinks: [SummaryDrink]) -> BACLabel { .dangerous }
    public static func historyWrite(uid: String, nightId: String, startedAt: Date, endedAt: Date, peak: BACLabel) -> FirestoreWrite {
        FirestoreWrite(path: "", op: .set)
    }
    /// Ended nights that have no summary yet (first app open after this tier).
    public static func missing(endedNightIds: [String], existing: Set<String>) -> [String] { [] }
}
