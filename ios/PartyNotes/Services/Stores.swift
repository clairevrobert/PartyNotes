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
    func loadLatestNight() async throws -> (id: String, night: Night, drinks: [LoggedDrink])?
    func saveNight(id: String, night: Night, snapshot: (bac: Double, asOf: Date)) async throws
    func saveDrink(nightId: String, drink: LoggedDrink) async throws
}

/// Firestore implementation. Single-user fallback tier: owner's own copy only, no mirrors.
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

    func loadLatestNight() async throws -> (id: String, night: Night, drinks: [LoggedDrink])? {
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
        return (doc.documentID, night, drinks)
    }

    func saveNight(id: String, night: Night, snapshot: (bac: Double, asOf: Date)) async throws {
        try await nights.document(id).setData([
            "startedAt": Timestamp(date: night.startedAt),
            "lastActivityAt": Timestamp(date: night.lastActivityAt),
            "endedAt": night.endedAt.map { Timestamp(date: $0) } ?? NSNull(),
            "endReason": night.endReason?.rawValue ?? NSNull(),
            "checkedInAt": NSNull(),
            "circleIds": [String](),
            "snapshot": ["bac": snapshot.bac, "asOf": Timestamp(date: snapshot.asOf)],
        ])
    }

    func saveDrink(nightId: String, drink: LoggedDrink) async throws {
        try await nights.document(nightId).collection("drinks").document(drink.id).setData([
            "time": Timestamp(date: drink.time),
            "name": drink.name,
            "drinkType": drink.drinkType,
            "sizeMl": drink.sizeMl ?? NSNull(),
            "abvPercent": drink.abvPercent ?? NSNull(),
            "grams": drink.grams,
            "gramsBasis": drink.gramsBasis.rawValue,
            "flag": drink.flag.rawValue,
            "photoPath": NSNull(),
        ])
    }
}
