import Foundation
import FirebaseFirestore
import NightKit

/// Sends a NightKit write list to Firestore as ONE atomic batch (CONTRACTS section 3,
/// "Keeping mirrors in sync"). If it fails, nothing changes.
enum BatchWriter {
    static func commit(_ writes: [NightKit.FirestoreWrite]) async throws {
        guard !writes.isEmpty else { return }
        let db = Firestore.firestore()
        let batch = db.batch()
        for w in writes {
            let ref = db.document(w.path)
            switch w.op {
            case .delete: batch.deleteDocument(ref)
            // .create is a plain set here; the rules refuse to overwrite a circle, member, or
            // removed doc, which is how a party-code collision shows up.
            case .set, .create: batch.setData(convert(w.fields), forDocument: ref)
            case .merge: batch.setData(convert(w.fields), forDocument: ref, merge: true)
            }
        }
        try await batch.commit()
    }

    static func convert(_ fields: [String: NightKit.FieldValue]) -> [String: Any] {
        fields.mapValues(value)
    }

    private static func value(_ v: NightKit.FieldValue) -> Any {
        switch v {
        case .string(let s): return s
        case .double(let d): return d
        case .timestamp(let t): return Timestamp(date: t)
        case .serverTimestamp: return FirebaseFirestore.FieldValue.serverTimestamp()
        case .null: return NSNull()
        case .stringArray(let a): return a
        case .map(let m): return convert(m)
        }
    }

    static func isPermissionDenied(_ error: Error) -> Bool {
        (error as NSError).domain == FirestoreErrorDomain
            && (error as NSError).code == FirestoreErrorCode.permissionDenied.rawValue
    }
}
