import Foundation
import BACKit

// Night lifecycle (CONTRACTS.md section 3) with an injected Clock.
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
    case invalidGrams           // not finite or not positive
}

public final class NightTracker {
    public static let inactivityWindow: TimeInterval = 6 * 3600

    public private(set) var night: Night?
    public private(set) var drinks: [DrinkEvent]

    private let clock: Clock
    private let weightLbs: Double   // never logged or printed
    private let sex: Sex

    public init(clock: Clock, weightLbs: Double, sex: Sex,
                night: Night? = nil, drinks: [DrinkEvent] = []) {
        self.clock = clock
        self.weightLbs = weightLbs
        self.sex = sex
        self.night = night
        self.drinks = drinks
    }

    /// True when a night exists and is over (button, or 6 h since last activity).
    public var isEnded: Bool {
        guard let night else { return false }
        return night.endedAt != nil || inactivityElapsed(night)
    }

    /// True when a night exists and is still open.
    public var isActive: Bool { night != nil && !isEnded }

    /// App open / timer tick: writes endedAt = lastActivityAt + 6 h for an inactive night.
    public func evaluateInactivity() {
        guard var n = night, n.endedAt == nil, inactivityElapsed(n) else { return }
        n.endedAt = n.lastActivityAt.addingTimeInterval(Self.inactivityWindow)
        n.endReason = .inactivity
        night = n
    }

    /// Starts a night. `startedAt` may be up to 6 h before now, never in the future.
    public func startNight(startedAt: Date? = nil) throws {
        evaluateInactivity()
        guard !isActive else { throw NightError.nightAlreadyActive }
        let now = clock.now
        let start = startedAt ?? now
        guard start <= now else { throw NightError.startInFuture }
        guard now.timeIntervalSince(start) <= Self.inactivityWindow else { throw NightError.startTooEarly }
        night = Night(startedAt: start, lastActivityAt: now)
        drinks = []
    }

    /// Logs a drink as of the injected clock. `time` defaults to now.
    /// Activity time is the time of logging, not the drink's own time.
    public func logDrink(grams: Double, at time: Date? = nil) throws {
        evaluateInactivity()
        guard var n = night, !isEnded else { throw NightError.noActiveNight }
        guard grams.isFinite, grams > 0 else { throw NightError.invalidGrams }
        let now = clock.now
        let drinkTime = time ?? now
        guard drinkTime <= now else { throw NightError.drinkInFuture }
        guard now.timeIntervalSince(drinkTime) <= Self.inactivityWindow else { throw NightError.drinkTooOld }
        guard drinkTime >= n.startedAt else { throw NightError.drinkBeforeNightStart }
        drinks.append(DrinkEvent(time: drinkTime, grams: grams))
        n.lastActivityAt = now
        night = n
    }

    /// End the Night button: endedAt = now, endReason button. The level keeps decaying.
    public func endNight() throws {
        evaluateInactivity()
        guard var n = night, !isEnded else { throw NightError.noActiveNight }
        n.endedAt = clock.now
        n.endReason = .button
        night = n
    }

    /// Activity that is not a drink, such as a check-in. Restarts the 6-hour clock.
    public func recordActivity() throws {
        evaluateInactivity()
        guard var n = night, !isEnded else { throw NightError.noActiveNight }
        n.lastActivityAt = clock.now
        night = n
    }

    /// Current estimate from BACKit. An ended night keeps decaying until 0.
    public func estimate() throws -> BACEstimate {
        try BACKit.estimate(weightLbs: weightLbs, sex: sex, drinks: drinks, now: clock.now)
    }

    private func inactivityElapsed(_ n: Night) -> Bool {
        clock.now.timeIntervalSince(n.lastActivityAt) >= Self.inactivityWindow
    }
}
