import Foundation
import BACKit
import NightKit

// RED STUB: signatures only, so the tests compile and fail on their assertions.
// The real logic follows in the next commit.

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
    public static func personal(_ n: PersonalNight, timeZone: TimeZone) -> Set<TrophyId> { [] }

    /// Winners per circle trophy (uids), with no gating on whether the circle has ended.
    public static func circleWinners(_ members: [CircleMemberNight]) -> [TrophyId: Set<String>] { [:] }

    /// Trophies `uid` wins in this circle. Empty unless the circle has ended.
    public static func circleAwards(for uid: String, circle: CircleInfo, members: [CircleMemberNight],
                                    memberUids: Set<String>, removed: Set<String>, now: Date) -> Set<TrophyId> { [] }

    /// users/{uid}/trophies/{nightId}_{trophyId} creates for trophies not already awarded.
    public static func awardWrites(uid: String, nightId: String, trophies: Set<TrophyId>,
                                   existingAwardIds: Set<String>) -> [FirestoreWrite] { [] }

    public static func counts(_ earned: [TrophyId]) -> [TrophyId: Int] { [:] }
    public static func title(_ id: TrophyId) -> String { "" }
    public static func label(_ id: TrophyId, count: Int) -> String { "" }
}
