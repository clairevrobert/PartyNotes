import Foundation
import FirebaseFirestore
import BACKit
import NightKit
import AnalysisKit

/// Persistence boundary so the model can be driven without Firebase.
protocol PartyStore {
    func loadProfile() async throws -> Profile?
    func saveProfile(_ profile: Profile) async throws
    /// Most recent night (by startedAt) with its drinks, or nil.
    func loadLatestNight() async throws -> LoadedNight?
    /// One atomic batch: the owner's copy plus every circle mirror (NightKit builds the list).
    func commit(_ writes: [FirestoreWrite]) async throws
}

struct LoadedNight {
    var id: String
    var night: Night
    var drinks: [LoggedDrink]
    var circleIds: [String]
    var checkedInAt: Date?
}

/// Firestore implementation. The owner's copy; mirrors travel in the same batch (BatchWriter).
struct FirestorePartyStore: PartyStore {
    let uid: String
    private var db: Firestore { Firestore.firestore() }
    private var userDoc: DocumentReference { db.collection("users").document(uid) }
    private var profileDoc: DocumentReference { userDoc.collection("private").document("profile") }
    private var nights: CollectionReference { userDoc.collection("nights") }

    func loadProfile() async throws -> Profile? {
        let snap = try await profileDoc.getDocument()
        guard let data = snap.data(),
              let w = data["weightLbs"] as? Double, w.isFinite, w > 0,
              let s = (data["sex"] as? String).flatMap(Sex.init(firestoreValue:)) else { return nil }
        return Profile(weightLbs: w, sex: s)
    }

    func saveProfile(_ profile: Profile) async throws {
        try await profileDoc.setData([
            "weightLbs": profile.weightLbs,
            "sex": profile.sex.firestoreValue,
            "updatedAt": Timestamp(date: Date()),
        ])
    }

    func loadLatestNight() async throws -> LoadedNight? {
        let q = try await nights.order(by: "startedAt", descending: true).limit(to: 1).getDocuments()
        guard let doc = q.documents.first, let d = Optional(doc.data()),
              let started = (d["startedAt"] as? Timestamp)?.dateValue(),
              let last = (d["lastActivityAt"] as? Timestamp)?.dateValue() else { return nil }
        let night = Night(startedAt: started, lastActivityAt: last,
                          endedAt: (d["endedAt"] as? Timestamp)?.dateValue(),
                          endReason: (d["endReason"] as? String).flatMap(EndReason.init(rawValue:)))
        let drinkSnap = try await doc.reference.collection("drinks").order(by: "time").getDocuments()
        let drinks: [LoggedDrink] = drinkSnap.documents.compactMap { dd in
            let v = dd.data()
            guard let t = (v["time"] as? Timestamp)?.dateValue(),
                  let name = v["name"] as? String,
                  let grams = v["grams"] as? Double else { return nil }
            return LoggedDrink(id: dd.documentID, time: t, name: name,
                               drinkType: v["drinkType"] as? String ?? "other",
                               sizeMl: v["sizeMl"] as? Double, abvPercent: v["abvPercent"] as? Double,
                               grams: grams,
                               gramsBasis: (v["gramsBasis"] as? String).flatMap(GramsBasis.init(rawValue:)) ?? .user,
                               flag: (v["flag"] as? String).flatMap(DrinkFlag.init(rawValue:)) ?? .none)
        }
        return LoadedNight(id: doc.documentID, night: night, drinks: drinks,
                           circleIds: d["circleIds"] as? [String] ?? [],
                           checkedInAt: (d["checkedInAt"] as? Timestamp)?.dateValue())
    }

    func commit(_ writes: [FirestoreWrite]) async throws {
        try await BatchWriter.commit(writes)
    }
}
