import Foundation

// Public API per docs/CONTRACTS.md section 1. STUBS: compile, do not implement.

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

    /// mL x (abvPercent / 100) x 0.789
    public static func grams(sizeMl: Double, abvPercent: Double) -> Double {
        return 0 // stub
    }

    /// Full estimate from a person and their drinks, as of `now`.
    public static func estimate(weightLbs: Double, sex: Sex,
                                drinks: [DrinkEvent], now: Date) throws -> BACEstimate {
        return BACEstimate(bac: 0, label: .sober, hoursUntilZero: 0) // stub
    }

    /// Weight-independent decay of a stored value, used by viewers who cannot
    /// know the owner's weight. Never below 0.
    public static func decayed(bac: Double, from asOf: Date, to now: Date) -> Double {
        return bac // stub
    }

    public static func label(for bac: Double) -> BACLabel {
        return .sober // stub
    }
}
