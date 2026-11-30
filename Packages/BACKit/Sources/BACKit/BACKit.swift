import Foundation

// Public API per docs/CONTRACTS.md section 1. Pure logic: no UI, Firebase or network.
// No rounding anywhere in this file; round only for display.

public enum Sex { case male, female }

public struct DrinkEvent {
    public let time: Date
    public let grams: Double        // grams of pure alcohol
    public init(time: Date, grams: Double) {
        self.time = time
        self.grams = grams
    }
}

public enum BACLabel: String, CaseIterable {
    case sober, buzzed, tipsy, drunk, veryDrunk, blackoutRisk, dangerous
}

public struct BACEstimate {
    public let bac: Double            // percent points, never below 0
    public let label: BACLabel
    public let hoursUntilZero: Double // 0 if bac is 0
    public init(bac: Double, label: BACLabel, hoursUntilZero: Double) {
        self.bac = bac
        self.label = label
        self.hoursUntilZero = hoursUntilZero
    }
}

public enum BACError: Error { case invalidWeight }   // weight <= 0 or not finite

public protocol Clock { var now: Date { get } }   // injected so tests control time

public enum BACKit {
    public static let standardDrinkGrams = 14.0

    private static let gramsPerPound = 453.592
    private static let ethanolGramsPerMl = 0.789
    private static let eliminationPerHour = 0.015

    /// mL x (abvPercent / 100) x 0.789
    public static func grams(sizeMl: Double, abvPercent: Double) -> Double {
        sizeMl * (abvPercent / 100) * ethanolGramsPerMl
    }

    /// Full estimate from a person and their drinks, as of `now`.
    public static func estimate(weightLbs: Double, sex: Sex,
                                drinks: [DrinkEvent], now: Date) throws -> BACEstimate {
        guard weightLbs.isFinite, weightLbs > 0 else { throw BACError.invalidWeight }

        let r: Double = (sex == .male) ? 0.68 : 0.55
        let weightGrams = weightLbs * gramsPerPound

        // Rule 6 backstop: ignore drinks after `now`. Rule 1: sort by time.
        let ordered = drinks.filter { $0.time <= now }.sorted { $0.time < $1.time }

        var bac = 0.0
        var previous: Date? = nil
        for drink in ordered {
            if let previous {
                bac = max(0, bac - eliminationPerHour * hours(from: previous, to: drink.time))
            }
            bac += drink.grams / (weightGrams * r) * 100
            previous = drink.time
        }
        if let previous {
            bac = max(0, bac - eliminationPerHour * hours(from: previous, to: now))
        }

        return BACEstimate(bac: bac, label: label(for: bac),
                           hoursUntilZero: bac / eliminationPerHour)
    }

    /// Weight-independent decay of a stored value, used by viewers who cannot
    /// know the owner's weight. Never below 0.
    public static func decayed(bac: Double, from asOf: Date, to now: Date) -> Double {
        max(0, bac - eliminationPerHour * hours(from: asOf, to: now))
    }

    /// Highest band whose lower bound `bac` has reached, on the unrounded value.
    public static func label(for bac: Double) -> BACLabel {
        switch bac {
        case 0.30...: return .dangerous
        case 0.20...: return .blackoutRisk
        case 0.15...: return .veryDrunk
        case 0.08...: return .drunk
        case 0.05...: return .tipsy
        case 0.02...: return .buzzed
        default:      return .sober
        }
    }

    /// Elapsed hours, never negative.
    private static func hours(from start: Date, to end: Date) -> Double {
        max(0, end.timeIntervalSince(start)) / 3600
    }
}
