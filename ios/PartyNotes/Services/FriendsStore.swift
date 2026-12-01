import Foundation
import FirebaseFirestore
import BACKit
import FriendsKit
import NightKit

struct Person: Identifiable, Equatable {
    let uid: String
    var username: String
    var displayName: String
    var id: String { uid }
}

/// One finished night as a friend sees it (users/{uid}/history/{nightId}).
struct HistoryEntry: Identifiable, Equatable {
    let id: String
    var startedAt: Date
    var endedAt: Date
    var label: BACLabel
}

/// One night from the owner's own data, for the "my profile" page.
struct OwnNightEntry: Identifiable {
    let id: String
    var startedAt: Date
    var endedAt: Date?
    var circleIds: [String]
    var drinks: [SummaryDrink]
    var grams: Double { drinks.reduce(0) { $0 + $1.grams } }
    var drinkCount: Int { drinks.filter { $0.grams > 0 }.count }
}

/// One earned trophy (users/{uid}/trophies/{nightId_trophyId}). Document id = nightId_trophyId.
struct TrophyAward: Identifiable, Equatable {
    let id: String
    var trophyId: String
    var nightId: String
    var earnedAt: Date
}

struct InviteInfo: Identifiable, Equatable {
    let circleId: String
    var fromUid: String
    var fromName: String
    var circleName: String?
    var id: String { circleId }
}

/// Firestore reads for friends, invites and history. Writes go through BatchWriter with
/// the FirestoreWrite lists FriendsKit builds.
struct FriendsStore {
    private var db: Firestore { Firestore.firestore() }

    func person(uid: String) async throws -> Person? {
        let snap = try await db.collection("users").document(uid).getDocument()
        guard let d = snap.data() else { return nil }
        return Person(uid: uid, username: d["username"] as? String ?? "",
                      displayName: d["displayName"] as? String ?? "Someone")
    }

    /// Exact lookup only: the registry allows a get, never a list.
    func lookup(username: String) async throws -> Person? {
        let reg = try await db.collection("usernames").document(username).getDocument()
        guard let uid = reg.data()?["uid"] as? String else { return nil }
        return try await person(uid: uid)
    }

    func friendUids(me: String) async throws -> [String] {
        let snap = try await db.collection("friendships").whereField("uids", arrayContains: me).getDocuments()
        return snap.documents.compactMap { ($0.data()["uids"] as? [String])?.first { $0 != me } }
    }

    func incomingRequestUids(me: String) async throws -> [String] {
        try await db.collection("users").document(me).collection("friendRequests").getDocuments()
            .documents.map(\.documentID)
    }

    func invites(me: String) async throws -> [(circleId: String, fromUid: String, circleName: String?)] {
        try await db.collection("users").document(me).collection("invites").getDocuments().documents.compactMap {
            guard let from = $0.data()["fromUid"] as? String else { return nil }
            return ($0.documentID, from, $0.data()["circleName"] as? String)
        }
    }

    /// Trophies of `uid`: your own, or a friend's (the rules allow both).
    func trophies(uid: String) async throws -> [TrophyAward] {
        try await db.collection("users").document(uid).collection("trophies").getDocuments().documents.compactMap { d in
            let v = d.data()
            guard let t = v["trophyId"] as? String, let n = v["nightId"] as? String,
                  let e = (v["earnedAt"] as? Timestamp)?.dateValue() else { return nil }
            return TrophyAward(id: d.documentID, trophyId: t, nightId: n, earnedAt: e)
        }
    }

    func trophyAwardIds(uid: String) async throws -> Set<String> {
        Set(try await db.collection("users").document(uid).collection("trophies").getDocuments().documents.map(\.documentID))
    }

    func history(uid: String) async throws -> [HistoryEntry] {
        let snap = try await db.collection("users").document(uid).collection("history")
            .order(by: "startedAt", descending: true).getDocuments()
        return snap.documents.compactMap { d in
            let v = d.data()
            guard let s = (v["startedAt"] as? Timestamp)?.dateValue(),
                  let e = (v["endedAt"] as? Timestamp)?.dateValue(),
                  let l = (v["peakLabel"] as? String).flatMap(BACLabel.init(rawValue:)) else { return nil }
            return HistoryEntry(id: d.documentID, startedAt: s, endedAt: e, label: l)
        }
    }

    func historyIds(uid: String) async throws -> Set<String> {
        Set(try await db.collection("users").document(uid).collection("history").getDocuments().documents.map(\.documentID))
    }

    /// The owner's most recent nights with their drinks (own data only).
    func ownNights(me: String, limit: Int = 60) async throws -> [OwnNightEntry] {
        let snap = try await db.collection("users").document(me).collection("nights")
            .order(by: "startedAt", descending: true).limit(to: limit).getDocuments()
        var out: [OwnNightEntry] = []
        for doc in snap.documents {
            let d = doc.data()
            guard let s = (d["startedAt"] as? Timestamp)?.dateValue() else { continue }
            let drinkSnap = try await doc.reference.collection("drinks").getDocuments()
            let drinks: [SummaryDrink] = drinkSnap.documents.compactMap {
                guard let t = ($0.data()["time"] as? Timestamp)?.dateValue(),
                      let g = $0.data()["grams"] as? Double else { return nil }
                return SummaryDrink(time: t, grams: g)
            }
            out.append(OwnNightEntry(id: doc.documentID, startedAt: s,
                                     endedAt: (d["endedAt"] as? Timestamp)?.dateValue(),
                                     circleIds: d["circleIds"] as? [String] ?? [], drinks: drinks))
        }
        return out
    }

    func commit(_ writes: [FirestoreWrite]) async throws { try await BatchWriter.commit(writes) }
}
