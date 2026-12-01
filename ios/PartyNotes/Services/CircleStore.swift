import Foundation
import FirebaseFirestore
import NightKit

struct MemberInfo: Identifiable, Equatable {
    let id: String          // uid
    var displayName: String
}

/// Reads of one circle and its mirrors (CONTRACTS section 3). Writes go through
/// BatchWriter using NightKit's write lists.
struct FirestoreCircleStore {
    private var db: Firestore { Firestore.firestore() }

    /// Nil when the circle does not exist. Throws permission-denied for a non-member.
    func loadCircle(_ id: String) async throws -> CircleInfo? {
        let snap = try await db.collection("circles").document(id).getDocument()
        guard let d = snap.data(), let creator = d["creatorUid"] as? String,
              let created = (d["createdAt"] as? Timestamp)?.dateValue() else { return nil }
        return CircleInfo(id: id, creatorUid: creator, createdAt: created, name: d["name"] as? String)
    }

    func writeProfileName(uid: String, displayName: String) async throws {
        try await db.collection("users").document(uid).setData(
            ["displayName": displayName, "createdAt": Timestamp(date: Date())], merge: true)
    }

    func listenMembers(_ id: String, _ handler: @escaping (Result<[MemberInfo], Error>) -> Void) -> ListenerRegistration {
        db.collection("circles").document(id).collection("members").addSnapshotListener { snap, error in
            if let error { handler(.failure(error)); return }
            handler(.success((snap?.documents ?? []).map {
                MemberInfo(id: $0.documentID, displayName: $0.data()["displayName"] as? String ?? "Member")
            }))
        }
    }

    func listenNights(_ id: String, _ handler: @escaping (Result<[NightSource], Error>) -> Void) -> ListenerRegistration {
        db.collection("circles").document(id).collection("nights").addSnapshotListener { snap, error in
            if let error { handler(.failure(error)); return }
            handler(.success((snap?.documents ?? []).compactMap { Self.night($0.documentID, $0.data(), circle: id) }))
        }
    }

    func listenDrinks(circle: String, nightId: String,
                      _ handler: @escaping (Result<[DrinkRecord], Error>) -> Void) -> ListenerRegistration {
        db.collection("circles").document(circle).collection("nights").document(nightId)
            .collection("drinks").order(by: "time").addSnapshotListener { snap, error in
                if let error { handler(.failure(error)); return }
                handler(.success((snap?.documents ?? []).compactMap { Self.drink($0.documentID, $0.data()) }))
            }
    }

    static func night(_ id: String, _ d: [String: Any], circle: String) -> NightSource? {
        guard let owner = d["ownerUid"] as? String,
              let started = (d["startedAt"] as? Timestamp)?.dateValue(),
              let last = (d["lastActivityAt"] as? Timestamp)?.dateValue() else { return nil }
        let snap = d["snapshot"] as? [String: Any] ?? [:]
        return NightSource(id: id, ownerUid: owner, startedAt: started, lastActivityAt: last,
                           endedAt: (d["endedAt"] as? Timestamp)?.dateValue(),
                           endReason: (d["endReason"] as? String).flatMap(EndReason.init(rawValue:)),
                           checkedInAt: (d["checkedInAt"] as? Timestamp)?.dateValue(),
                           circleIds: [circle],
                           snapshotBAC: snap["bac"] as? Double ?? 0,
                           snapshotAsOf: (snap["asOf"] as? Timestamp)?.dateValue() ?? last)
    }

    static func drink(_ id: String, _ d: [String: Any]) -> DrinkRecord? {
        guard let t = (d["time"] as? Timestamp)?.dateValue(), let name = d["name"] as? String else { return nil }
        return DrinkRecord(id: id, time: t, name: name, drinkType: d["drinkType"] as? String ?? "other",
                           sizeMl: d["sizeMl"] as? Double, abvPercent: d["abvPercent"] as? Double,
                           flag: d["flag"] as? String ?? "none")
    }
}
