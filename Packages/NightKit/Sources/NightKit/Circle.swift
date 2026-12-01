import Foundation
import BACKit

// Circle and mirror logic (CONTRACTS.md section 3). Pure code: no Firebase, no network.
// Functions return `FirestoreWrite` lists. The app turns one list into one Firestore batch;
// the sync check sends the same list to the emulator.
// STUB: every function compiles and returns an empty or default value. No behavior yet.

public enum FieldValue: Equatable {
    case string(String)
    case double(Double)
    case timestamp(Date)
    case serverTimestamp
    case null
    case stringArray([String])
    case map([String: FieldValue])
}

public struct FirestoreWrite: Equatable {
    public enum Op: Equatable { case set, merge, delete, create }
    public var path: String
    public var op: Op
    public var fields: [String: FieldValue]
    public init(path: String, op: Op, fields: [String: FieldValue] = [:]) {
        self.path = path; self.op = op; self.fields = fields
    }
}

public enum CircleError: Error, Equatable {
    case notCreator, removed, alreadyMember, circleTooOld, circleEnded, notMember, cannotShare
}

public struct CircleInfo: Equatable {
    public var id: String
    public var creatorUid: String
    public var createdAt: Date
    public init(id: String, creatorUid: String, createdAt: Date) {
        self.id = id; self.creatorUid = creatorUid; self.createdAt = createdAt
    }
}

/// A member's most recent night in one circle (from the mirror).
public struct MemberNight: Equatable {
    public var uid: String
    public var lastActivityAt: Date
    public var endedAt: Date?
    public init(uid: String, lastActivityAt: Date, endedAt: Date? = nil) {
        self.uid = uid; self.lastActivityAt = lastActivityAt; self.endedAt = endedAt
    }
}

public struct DrinkRecord: Equatable {
    public var id: String
    public var time: Date
    public var name: String
    public var drinkType: String
    public var sizeMl: Double?
    public var abvPercent: Double?
    public var flag: String
    public var photoPath: String?
    public var gramsBasis: String
    public init(id: String, time: Date, name: String, drinkType: String,
                sizeMl: Double?, abvPercent: Double?, flag: String = "none",
                photoPath: String? = nil, gramsBasis: String = "ai") {
        self.id = id; self.time = time; self.name = name; self.drinkType = drinkType
        self.sizeMl = sizeMl; self.abvPercent = abvPercent; self.flag = flag
        self.photoPath = photoPath; self.gramsBasis = gramsBasis
    }
}

/// The owner's source night, with what a mirror needs.
public struct NightSource: Equatable {
    public var id: String
    public var ownerUid: String
    public var startedAt: Date
    public var lastActivityAt: Date
    public var endedAt: Date?
    public var endReason: EndReason?
    public var checkedInAt: Date?
    public var circleIds: [String]
    public var snapshotBAC: Double
    public var snapshotAsOf: Date
    public init(id: String, ownerUid: String, startedAt: Date, lastActivityAt: Date,
                endedAt: Date? = nil, endReason: EndReason? = nil, checkedInAt: Date? = nil,
                circleIds: [String] = [], snapshotBAC: Double = 0, snapshotAsOf: Date) {
        self.id = id; self.ownerUid = ownerUid; self.startedAt = startedAt
        self.lastActivityAt = lastActivityAt; self.endedAt = endedAt; self.endReason = endReason
        self.checkedInAt = checkedInAt; self.circleIds = circleIds
        self.snapshotBAC = snapshotBAC; self.snapshotAsOf = snapshotAsOf
    }
}

public enum CircleRules {
    public static let codeLength = 8
    public static let codeAlphabet = "123456789ABCDEFGHJKLMNPQRSTUVWXYZ"
    public static let maxAge: TimeInterval = 3 * 24 * 3600
    public static let shareLookback: TimeInterval = 12 * 3600

    /// What the join field does with typed text: trim, then uppercase.
    public static func normalizeCode(_ typed: String) -> String { typed }

    public static func generateCode(using rng: inout some RandomNumberGenerator) -> String { "" }

    /// Retries until `exists` says the code is free.
    public static func generateUniqueCode(using rng: inout some RandomNumberGenerator,
                                          exists: (String) -> Bool) -> String { "" }

    /// circles/{code} plus the creator's members/{uid}, to be committed as one batch.
    public static func create(code: String, creatorUid: String, displayName: String) -> [FirestoreWrite] { [] }

    /// members/{uid} only. The circle doc is unreadable to a non-member, so the rules
    /// (age, removed) decide; `knownCircle` is passed when the app does know it.
    public static func join(circleId: String, uid: String, displayName: String,
                            knownCircle: CircleInfo?, removed: Bool, ended: Bool,
                            now: Date) throws -> [FirestoreWrite] { [] }

    /// Creator only: delete members/{target}, create removed/{target}.
    public static func remove(circle: CircleInfo, actor: String, target: String,
                              now: Date) throws -> [FirestoreWrite] { [] }

    /// A member leaving deletes only their own members doc.
    public static func leave(circleId: String, uid: String) -> [FirestoreWrite] { [] }

    /// Derived, never stored (CONTRACTS section 3 "Circle end").
    public static func isEnded(circle: CircleInfo, memberNights: [MemberNight],
                               members: Set<String>, removed: Set<String>, now: Date) -> Bool { false }

    public static func canJoin(circle: CircleInfo, removed: Set<String>, uid: String,
                               ended: Bool, now: Date) -> Bool { false }

    public static func canShare(nightStartedAt: Date, circle: CircleInfo,
                                ended: Bool, now: Date) -> Bool { false }
}

public enum NightSync {
    /// Source night doc plus one mirror night doc per circle id.
    public static func nightWrites(_ n: NightSource) -> [FirestoreWrite] { [] }

    /// Source drink plus one mirror drink per circle, then the night docs (activity, snapshot).
    public static func addDrink(_ d: DrinkRecord, to n: NightSource) -> [FirestoreWrite] { [] }

    public static func deleteDrink(id: String, from n: NightSource) -> [FirestoreWrite] { [] }

    /// Attaches the night to a circle: circleIds gets the code, a mirror night and all
    /// its drinks are created. Throws `.cannotShare` when the sharing guards fail.
    public static func attach(_ n: NightSource, drinks: [DrinkRecord], to circle: CircleInfo,
                              ended: Bool, now: Date) throws -> (night: NightSource, writes: [FirestoreWrite]) {
        (n, [])
    }

    /// End the Night: endedAt = now, endReason button, on the source and every mirror.
    public static func endNight(_ n: NightSource, now: Date) -> (night: NightSource, writes: [FirestoreWrite]) {
        (n, [])
    }

    /// Check-in on the source and every mirror. Counts as activity.
    public static func checkIn(_ n: NightSource, now: Date) -> (night: NightSource, writes: [FirestoreWrite]) {
        (n, [])
    }

    /// App open: ended-by-inactivity nights get endedAt = lastActivityAt + 6 h.
    public static func evaluateOnOpen(_ n: NightSource, now: Date) -> (night: NightSource, writes: [FirestoreWrite]) {
        (n, [])
    }
}

public enum CircleMembership: Equatable { case member, removed, notMember }

public struct DrinkDisplay: Equatable {
    public var name: String
    public var isWater: Bool
    public var sizeMl: Double?
    public var abvPercent: Double?
    public var flag: String
}

public struct MemberDisplay: Equatable {
    public var label: BACLabel
    public var hoursUntilZero: Double
    public var isEnded: Bool
    public var checkedIn: Bool
    public var drinks: [DrinkDisplay]
}

public struct GroupTotals: Equatable {
    public var grams: Double
    public var drinkCount: Int
}

public enum CircleView {
    public static func membership(uid: String, members: Set<String>, removed: Set<String>) -> CircleMembership { .notMember }

    /// What a member's screen shows for another member. Never a raw BAC number.
    public static func display(night: NightSource, drinks: [DrinkRecord], now: Date) -> MemberDisplay {
        MemberDisplay(label: .dangerous, hoursUntilZero: -1, isEnded: false, checkedIn: false, drinks: [])
    }

    /// Sum of BACKit.grams over drinks with grams above 0, and their count.
    public static func totals(_ drinks: [DrinkRecord]) -> GroupTotals { GroupTotals(grams: -1, drinkCount: -1) }
}
