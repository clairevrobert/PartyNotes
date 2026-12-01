import Foundation
import BACKit
import NightKit

// Trophy logic (docs/CONTRACTS.md section 3 "Stretch 1b"). Pure code: no Firebase, no network.
// Writes come back as NightKit.FirestoreWrite lists; the app sends one list as one batch.

public enum TrophyId: String, CaseIterable {
    case untouchedLiver = "untouched_liver"
    case hydroHomie = "hydro_homie"
    case buzzingForJoy = "buzzing_for_joy"
    case goldilocksZone = "goldilocks_zone"
    case heavyweightChampion = "heavyweight_champion"
    case speedrunner = "speedrunner"
    case earlyCheckout = "early_checkout"
    case cinderellaAward = "cinderella_award"
    case lastCallLegend = "last_call_legend"
}

/// What the owner's device knows about one finished night (BAC peak needs the owner's weight).
public struct PersonalNight: Equatable {
    public var startedAt: Date
    public var endedAt: Date
    public var endReason: EndReason
    public var peak: BACLabel
    public var alcoholicDrinkCount: Int
    public init(startedAt: Date, endedAt: Date, endReason: EndReason, peak: BACLabel, alcoholicDrinkCount: Int) {
        self.startedAt = startedAt; self.endedAt = endedAt; self.endReason = endReason
        self.peak = peak; self.alcoholicDrinkCount = alcoholicDrinkCount
    }
}

/// One member's night in a circle, as read from the mirror.
public struct CircleMemberNight: Equatable {
    public var night: NightSource
    public var drinks: [DrinkRecord]
    public init(night: NightSource, drinks: [DrinkRecord]) { self.night = night; self.drinks = drinks }
    public var uid: String { night.ownerUid }
}

public enum Trophies {
    // MARK: personal trophies (the owner's device, at the end of the night)

    /// Cinderella needs a start no earlier than 6:00 local; every other rule uses only the peak level
    /// and the alcoholic drink count (no drink-count minimum).
    public static func personal(_ n: PersonalNight, timeZone: TimeZone) -> Set<TrophyId> {
        var won: Set<TrophyId> = []
        if n.alcoholicDrinkCount == 0 { won.insert(.untouchedLiver) }
        if n.peak == .buzzed { won.insert(.buzzingForJoy) }
        if n.peak == .drunk { won.insert(.goldilocksZone) }
        if cinderella(n, timeZone) { won.insert(.cinderellaAward) }
        return won
    }

    private static func cinderella(_ n: PersonalNight, _ zone: TimeZone) -> Bool {
        guard n.endReason == .button else { return false }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        guard cal.component(.hour, from: n.startedAt) >= 6,
              let midnight = cal.nextDate(after: n.startedAt, matching: DateComponents(hour: 0, minute: 0, second: 0),
                                          matchingPolicy: .nextTime) else { return false }
        return n.endedAt < midnight
    }

    // MARK: circle trophies (every member's device, once the circle has ended)

    private static let tieSeconds: TimeInterval = 1
    private static let tieGrams = 0.001
    private static let tieMl = 1.0

    /// Grams for one mirrored drink; no size or no ABV is the "unsure" case, one standard drink.
    private static func grams(_ d: DrinkRecord) -> Double {
        guard let size = d.sizeMl, let abv = d.abvPercent else { return BACKit.standardDrinkGrams }
        return BACKit.grams(sizeMl: size, abvPercent: abv)
    }
    private static func waterMl(_ d: DrinkRecord) -> Double { d.abvPercent == 0 ? (d.sizeMl ?? 0) : 0 }

    /// Everyone whose value is within `tie` of the best one, if the best passes `floor`. Empty otherwise.
    private static func leaders(_ values: [(uid: String, v: Double)], best: (Double, Double) -> Bool,
                                tie: Double, floor: Double? = nil) -> Set<String> {
        guard var top = values.first?.v else { return [] }
        for e in values where best(e.v, top) { top = e.v }
        if let floor, top <= floor { return [] }
        return Set(values.filter { abs($0.v - top) <= tie }.map(\.uid))
    }

    /// Winners per circle trophy (uids). No gating on whether the circle has ended; needs 2 members.
    /// A trophy with no winner has no entry.
    public static func circleWinners(_ input: [CircleMemberNight]) -> [TrophyId: Set<String>] {
        // One night per member: the most recent.
        var latest: [String: CircleMemberNight] = [:]
        for m in input where latest[m.uid].map({ $0.night.startedAt < m.night.startedAt }) ?? true { latest[m.uid] = m }
        let members = latest.values.sorted { $0.uid < $1.uid }
        guard members.count >= 2 else { return [:] }

        var out: [TrophyId: Set<String>] = [:]
        func put(_ id: TrophyId, _ uids: Set<String>) { if !uids.isEmpty { out[id] = uids } }

        put(.hydroHomie, leaders(members.map { ($0.uid, $0.drinks.map(waterMl).reduce(0, +)) },
                                 best: >, tie: tieMl, floor: 0))
        put(.heavyweightChampion, leaders(members.map { ($0.uid, $0.drinks.map(grams).filter { $0 > 0 }.reduce(0, +)) },
                                          best: >, tie: tieGrams, floor: 0))

        // Smallest gap between consecutive alcoholic drinks, members with at least 2 of them.
        let gaps: [(uid: String, v: Double)] = members.compactMap { m in
            let times = m.drinks.filter { grams($0) > 0 }.map(\.time).sorted()
            guard times.count >= 2 else { return nil }
            let g = zip(times, times.dropFirst()).map { $1.timeIntervalSince($0) }.min()!
            return (m.uid, g)
        }
        if gaps.count >= 2 { put(.speedrunner, leaders(gaps, best: <, tie: tieSeconds)) }

        // First to tap out: button endings only.
        let buttons: [(uid: String, v: Double)] = members.compactMap { m in
            guard m.night.endReason == .button, let e = m.night.endedAt else { return nil }
            return (m.uid, e.timeIntervalSince1970)
        }
        put(.earlyCheckout, leaders(buttons, best: <, tie: tieSeconds))

        // Last one standing: endedAt for a button ending, lastActivityAt otherwise.
        put(.lastCallLegend, leaders(members.map { m in
            let end = (m.night.endReason == .button ? m.night.endedAt : nil) ?? m.night.lastActivityAt
            return (m.uid, end.timeIntervalSince1970)
        }, best: >, tie: tieSeconds))
        return out
    }

    /// Trophies `uid` wins in this circle. Empty unless the circle has ended (NightKit's derived rule);
    /// removed or departed members are ignored.
    public static func circleAwards(for uid: String, circle: CircleInfo, members: [CircleMemberNight],
                                    memberUids: Set<String>, removed: Set<String>, now: Date) -> Set<TrophyId> {
        let current = members.filter { memberUids.contains($0.uid) && !removed.contains($0.uid) }
        let nights = current.map { MemberNight(uid: $0.uid, lastActivityAt: $0.night.lastActivityAt, endedAt: $0.night.endedAt) }
        guard CircleRules.isEnded(circle: circle, memberNights: nights, members: memberUids, removed: removed, now: now)
        else { return [] }
        return Set(circleWinners(current).filter { $0.value.contains(uid) }.map(\.key))
    }

    // MARK: writes, counts, labels

    /// users/{uid}/trophies/{nightId}_{trophyId} creates for trophies not already awarded, sorted by id.
    public static func awardWrites(uid: String, nightId: String, trophies: Set<TrophyId>,
                                   existingAwardIds: Set<String>) -> [FirestoreWrite] {
        trophies.sorted { $0.rawValue < $1.rawValue }.compactMap { t in
            let id = "\(nightId)_\(t.rawValue)"
            guard !existingAwardIds.contains(id) else { return nil }
            return FirestoreWrite(path: "users/\(uid)/trophies/\(id)", op: .create,
                                  fields: ["trophyId": .string(t.rawValue), "nightId": .string(nightId),
                                           "earnedAt": .serverTimestamp])
        }
    }

    public static func counts(_ earned: [TrophyId]) -> [TrophyId: Int] {
        earned.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    public static func title(_ id: TrophyId) -> String {
        switch id {
        case .untouchedLiver: return "The Untouched Liver"
        case .hydroHomie: return "The Hydro Homie"
        case .buzzingForJoy: return "Buzzing for Joy"
        case .goldilocksZone: return "The Goldilocks Zone"
        case .heavyweightChampion: return "The Heavyweight Champion"
        case .speedrunner: return "The Speedrunner"
        case .earlyCheckout: return "The Early Checkout"
        case .cinderellaAward: return "The Cinderella Award"
        case .lastCallLegend: return "Last Call Legend"
        }
    }

    /// "The Hydro Homie x3"; no suffix for a single win.
    public static func label(_ id: TrophyId, count: Int) -> String {
        count > 1 ? "\(title(id)) x\(count)" : title(id)
    }
}
