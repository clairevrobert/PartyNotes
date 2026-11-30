import Foundation
import BACKit

// STUB: API only, behavior not implemented yet (tests first).
// No BAC math here: all of it goes through BACKit.

public enum EndReason: String, Equatable { case button, inactivity }

public struct Night: Equatable {
    public var startedAt: Date
    public var lastActivityAt: Date
    public var endedAt: Date?
    public var endReason: EndReason?
    public init(startedAt: Date, lastActivityAt: Date, endedAt: Date? = nil, endReason: EndReason? = nil) {
        self.startedAt = startedAt
        self.lastActivityAt = lastActivityAt
        self.endedAt = endedAt
        self.endReason = endReason
    }
}

public enum NightError: Error, Equatable {
    case noActiveNight          // caller should ask "Start tonight?"
    case nightAlreadyActive
    case drinkInFuture
    case drinkBeforeNightStart
    case drinkTooOld            // more than 6 h before now
    case startInFuture
    case startTooEarly          // more than 6 h before now
}

public final class NightTracker {
    public static let inactivityWindow: TimeInterval = 6 * 3600

    public private(set) var night: Night?
    public private(set) var drinks: [DrinkEvent]

    public init(clock: Clock, weightLbs: Double, sex: Sex,
                night: Night? = nil, drinks: [DrinkEvent] = []) {
        self.night = night
        self.drinks = drinks
    }

    /// True when the night is over (button, or 6 h since last activity).
    public var isEnded: Bool { false }

    /// App open / timer tick: writes endedAt for an inactive night.
    public func evaluateInactivity() {}

    public func startNight(startedAt: Date? = nil) throws {}

    /// Logs a drink as of the injected clock. `time` defaults to now.
    public func logDrink(grams: Double, at time: Date? = nil) throws {}

    public func estimate() throws -> BACEstimate {
        BACEstimate(bac: 0, label: .sober, hoursUntilZero: 0)
    }
}
