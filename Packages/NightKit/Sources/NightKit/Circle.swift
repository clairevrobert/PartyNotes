import Foundation
import BACKit

// Circle and mirror logic (CONTRACTS.md section 3). Pure code: no Firebase, no network.
// Functions return `FirestoreWrite` lists. The app turns one list into one Firestore batch;
// the sync check sends the same list to the emulator.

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
    /// Stretch 1b. Nil for circles created before names existed.
    public var name: String?
    public init(id: String, creatorUid: String, createdAt: Date, name: String? = nil) {
        self.id = id; self.creatorUid = creatorUid; self.createdAt = createdAt; self.name = name
    }
    /// What screens show: the name, or "Party <code>" for an older circle.
    public var displayName: String { name ?? "Party \(id)" }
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
    /// Logged grams. Kept on the owner's copy only; never mirrored.
    public var grams: Double?
    public init(id: String, time: Date, name: String, drinkType: String,
                sizeMl: Double?, abvPercent: Double?, flag: String = "none",
                photoPath: String? = nil, gramsBasis: String = "ai", grams: Double? = nil) {
        self.id = id; self.time = time; self.name = name; self.drinkType = drinkType
        self.sizeMl = sizeMl; self.abvPercent = abvPercent; self.flag = flag
        self.photoPath = photoPath; self.gramsBasis = gramsBasis; self.grams = grams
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

/// Circle names (CONTRACTS section 3 "Stretch 1b"): 1 to 40 characters, never blank.
public enum CircleNaming {
    public static let maxLength = 40

    /// A custom name trimmed and cut to 40 characters, or "<creator>’s Party Circle" when it is blank.
    public static func resolve(custom: String?, creatorName: String) -> String {
        let trimmed = (custom ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return String(trimmed.prefix(maxLength)) }
        let creator = creatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = creator.isEmpty ? "Party Circle" : "\(creator)’s Party Circle"
        return String(base.prefix(maxLength))
    }
}

public enum CircleRules {
    public static let codeLength = 8
    /// 33 characters: no 0, O, I (Claire, Dec 1, 2026; CONTRACTS section 3 lists the old set).
    public static let codeAlphabet = "123456789ABCDEFGHJKLMNPQRSTUVWXYZ"
    public static let maxAge: TimeInterval = 3 * 24 * 3600
    public static let shareLookback: TimeInterval = 12 * 3600

    /// What the join field does with typed text: trim, then uppercase.
    public static func normalizeCode(_ typed: String) -> String {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    public static func generateCode(using rng: inout some RandomNumberGenerator) -> String {
        let chars = Array(codeAlphabet)
        return String((0..<codeLength).map { _ in chars.randomElement(using: &rng)! })
    }

    /// Retries until `exists` says the code is free (CONTRACTS: collision means a new code).
    public static func generateUniqueCode(using rng: inout some RandomNumberGenerator,
                                          exists: (String) -> Bool) -> String {
        while true {
            let code = generateCode(using: &rng)
            if !exists(code) { return code }
        }
    }

    /// circles/{code} plus the creator's members/{uid}, to be committed as one batch.
    public static func create(code: String, creatorUid: String, displayName: String,
                              name: String? = nil) -> [FirestoreWrite] {
        [FirestoreWrite(path: "circles/\(code)", op: .create,
                        fields: ["creatorUid": .string(creatorUid), "createdAt": .serverTimestamp,
                                 "name": .string(CircleNaming.resolve(custom: name, creatorName: displayName))]),
         FirestoreWrite(path: "circles/\(code)/members/\(creatorUid)", op: .create,
                        fields: ["displayName": .string(displayName), "joinedAt": .serverTimestamp])]
    }

    /// members/{uid} only. A non-member cannot read the circle doc, so the rules (age,
    /// removed) are the real guard; the checks here use whatever the app already knows.
    public static func join(circleId: String, uid: String, displayName: String,
                            knownCircle: CircleInfo?, removed: Bool, ended: Bool,
                            now: Date) throws -> [FirestoreWrite] {
        if removed { throw CircleError.removed }
        if ended { throw CircleError.circleEnded }
        if let c = knownCircle, now.timeIntervalSince(c.createdAt) >= maxAge { throw CircleError.circleTooOld }
        return [FirestoreWrite(path: "circles/\(circleId)/members/\(uid)", op: .create,
                               fields: ["displayName": .string(displayName), "joinedAt": .serverTimestamp])]
    }

    /// Creator only: delete members/{target}, create removed/{target}.
    public static func remove(circle: CircleInfo, actor: String, target: String,
                              now: Date) throws -> [FirestoreWrite] {
        guard actor == circle.creatorUid else { throw CircleError.notCreator }
        return [FirestoreWrite(path: "circles/\(circle.id)/members/\(target)", op: .delete),
                FirestoreWrite(path: "circles/\(circle.id)/removed/\(target)", op: .create,
                               fields: ["removedAt": .timestamp(now)])]
    }

    /// A member leaving deletes only their own members doc.
    public static func leave(circleId: String, uid: String) -> [FirestoreWrite] {
        [FirestoreWrite(path: "circles/\(circleId)/members/\(uid)", op: .delete)]
    }

    static func nightIsOver(_ n: MemberNight, now: Date) -> Bool {
        n.endedAt != nil || now.timeIntervalSince(n.lastActivityAt) >= NightTracker.inactivityWindow
    }

    /// Derived, never stored (CONTRACTS section 3 "Circle end"): 3 days since creation, or
    /// every current member's most recent night is over. Members with no night yet do not
    /// block this, but a circle where nobody has a night stays active until the 3-day cap.
    public static func isEnded(circle: CircleInfo, memberNights: [MemberNight],
                               members: Set<String>, removed: Set<String>, now: Date) -> Bool {
        if now.timeIntervalSince(circle.createdAt) >= maxAge { return true }
        let current = memberNights.filter { members.contains($0.uid) && !removed.contains($0.uid) }
        guard !current.isEmpty else { return false }
        return current.allSatisfy { nightIsOver($0, now: now) }
    }

    public static func canJoin(circle: CircleInfo, removed: Set<String>, uid: String,
                               ended: Bool, now: Date) -> Bool {
        !removed.contains(uid) && !ended && now.timeIntervalSince(circle.createdAt) < maxAge
    }

    public static func canShare(nightStartedAt: Date, circle: CircleInfo,
                                ended: Bool, now: Date) -> Bool {
        !ended && now.timeIntervalSince(circle.createdAt) < maxAge
            && nightStartedAt >= circle.createdAt.addingTimeInterval(-shareLookback)
    }
}

public enum NightSync {
    private static func opt(_ d: Date?) -> FieldValue { d.map { .timestamp($0) } ?? .null }

    private static func snapshot(_ n: NightSource) -> FieldValue {
        .map(["bac": .double(n.snapshotBAC), "asOf": .timestamp(n.snapshotAsOf)])
    }

    /// Fields shared by the source and every mirror (CONTRACTS section 3).
    private static func common(_ n: NightSource) -> [String: FieldValue] {
        ["startedAt": .timestamp(n.startedAt), "lastActivityAt": .timestamp(n.lastActivityAt),
         "endedAt": opt(n.endedAt), "endReason": n.endReason.map { .string($0.rawValue) } ?? .null,
         "checkedInAt": opt(n.checkedInAt), "snapshot": snapshot(n)]
    }

    private static func sourceNight(_ n: NightSource) -> FirestoreWrite {
        var f = common(n)
        f["circleIds"] = .stringArray(n.circleIds)
        return FirestoreWrite(path: "users/\(n.ownerUid)/nights/\(n.id)", op: .set, fields: f)
    }

    private static func mirrorNight(_ n: NightSource, _ circle: String) -> FirestoreWrite {
        var f = common(n)
        f["ownerUid"] = .string(n.ownerUid)
        return FirestoreWrite(path: "circles/\(circle)/nights/\(n.id)", op: .set, fields: f)
    }

    private static func sourceDrink(_ d: DrinkRecord, _ n: NightSource) -> FirestoreWrite {
        var f = mirrorFields(d)
        f["gramsBasis"] = .string(d.gramsBasis)
        f["photoPath"] = d.photoPath.map { .string($0) } ?? .null
        if let g = d.grams { f["grams"] = .double(g) }
        return FirestoreWrite(path: "users/\(n.ownerUid)/nights/\(n.id)/drinks/\(d.id)", op: .set, fields: f)
    }

    /// Display fields only: no photoPath, no gramsBasis, no grams.
    private static func mirrorFields(_ d: DrinkRecord) -> [String: FieldValue] {
        ["time": .timestamp(d.time), "name": .string(d.name), "drinkType": .string(d.drinkType),
         "sizeMl": d.sizeMl.map { .double($0) } ?? .null,
         "abvPercent": d.abvPercent.map { .double($0) } ?? .null,
         "flag": .string(d.flag)]
    }

    private static func mirrorDrink(_ d: DrinkRecord, _ n: NightSource, _ circle: String) -> FirestoreWrite {
        FirestoreWrite(path: "circles/\(circle)/nights/\(n.id)/drinks/\(d.id)", op: .set, fields: mirrorFields(d))
    }

    /// Source night doc plus one mirror night doc per circle id.
    public static func nightWrites(_ n: NightSource) -> [FirestoreWrite] {
        [sourceNight(n)] + n.circleIds.map { mirrorNight(n, $0) }
    }

    /// Source drink plus one mirror drink per circle, then the night docs. The caller has
    /// already set `lastActivityAt` and the new snapshot on `n`.
    public static func addDrink(_ d: DrinkRecord, to n: NightSource) -> [FirestoreWrite] {
        [sourceDrink(d, n)] + n.circleIds.map { mirrorDrink(d, n, $0) } + nightWrites(n)
    }

    public static func deleteDrink(id: String, from n: NightSource) -> [FirestoreWrite] {
        [FirestoreWrite(path: "users/\(n.ownerUid)/nights/\(n.id)/drinks/\(id)", op: .delete)]
            + n.circleIds.map { FirestoreWrite(path: "circles/\($0)/nights/\(n.id)/drinks/\(id)", op: .delete) }
            + nightWrites(n)
    }

    /// Attaches the night to a circle: circleIds gets the code, a mirror night and all
    /// its drinks are created. Throws `.cannotShare` when the sharing guards fail.
    public static func attach(_ n: NightSource, drinks: [DrinkRecord], to circle: CircleInfo,
                              ended: Bool, now: Date) throws -> (night: NightSource, writes: [FirestoreWrite]) {
        guard CircleRules.canShare(nightStartedAt: n.startedAt, circle: circle, ended: ended, now: now) else {
            throw CircleError.cannotShare
        }
        var updated = n
        if !updated.circleIds.contains(circle.id) { updated.circleIds.append(circle.id) }
        let writes = [sourceNight(updated), mirrorNight(updated, circle.id)]
            + drinks.map { mirrorDrink($0, updated, circle.id) }
        return (updated, writes)
    }

    /// End the Night: endedAt = now, endReason button, on the source and every mirror.
    /// A night that is already ended is left as it is.
    public static func endNight(_ n: NightSource, now: Date) -> (night: NightSource, writes: [FirestoreWrite]) {
        guard n.endedAt == nil else { return (n, []) }
        var u = n
        u.endedAt = now
        u.endReason = .button
        return (u, nightWrites(u))
    }

    /// Check-in on the source and every mirror. Counts as activity.
    public static func checkIn(_ n: NightSource, now: Date) -> (night: NightSource, writes: [FirestoreWrite]) {
        var u = n
        u.checkedInAt = now
        u.lastActivityAt = now
        return (u, nightWrites(u))
    }

    /// App open: a night with 6 h of silence gets endedAt = lastActivityAt + 6 h.
    public static func evaluateOnOpen(_ n: NightSource, now: Date) -> (night: NightSource, writes: [FirestoreWrite]) {
        guard n.endedAt == nil,
              now.timeIntervalSince(n.lastActivityAt) >= NightTracker.inactivityWindow else { return (n, []) }
        var u = n
        u.endedAt = n.lastActivityAt.addingTimeInterval(NightTracker.inactivityWindow)
        u.endReason = .inactivity
        return (u, nightWrites(u))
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
    public static func membership(uid: String, members: Set<String>, removed: Set<String>) -> CircleMembership {
        if members.contains(uid) { return .member }
        return removed.contains(uid) ? .removed : .notMember
    }

    /// What a member's screen shows for another member. Never a raw BAC number.
    public static func display(night: NightSource, drinks: [DrinkRecord], now: Date) -> MemberDisplay {
        let bac = BACKit.decayed(bac: night.snapshotBAC, from: night.snapshotAsOf, to: now)
        // Per-hour rate read from BACKit (its constant is private), not copied here.
        let perHour = 1 - BACKit.decayed(bac: 1, from: now, to: now.addingTimeInterval(3600))
        let over = night.endedAt != nil
            || now.timeIntervalSince(night.lastActivityAt) >= NightTracker.inactivityWindow
        return MemberDisplay(
            label: BACKit.label(for: bac),
            hoursUntilZero: bac / perHour,
            isEnded: over,
            checkedIn: night.checkedInAt != nil,
            drinks: drinks.map {
                DrinkDisplay(name: $0.name, isWater: $0.abvPercent == 0, sizeMl: $0.sizeMl,
                             abvPercent: $0.abvPercent, flag: $0.flag)
            })
    }

    /// Grams for one mirrored drink. A drink with no size or no ABV is the "unsure" case,
    /// logged as one standard drink (CONTRACTS section 2, rule 2).
    static func grams(_ d: DrinkRecord) -> Double {
        guard let size = d.sizeMl, let abv = d.abvPercent else { return BACKit.standardDrinkGrams }
        return BACKit.grams(sizeMl: size, abvPercent: abv)
    }

    /// Sum of BACKit grams over drinks with grams above 0, and their count (water is shown
    /// but not counted).
    public static func totals(_ drinks: [DrinkRecord]) -> GroupTotals {
        let g = drinks.map(grams).filter { $0 > 0 }
        return GroupTotals(grams: g.reduce(0, +), drinkCount: g.count)
    }
}
