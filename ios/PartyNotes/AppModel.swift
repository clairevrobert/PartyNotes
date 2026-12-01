import Foundation
import SwiftUI
import Combine
import BACKit
import NightKit
import AnalysisKit

/// Drives the single-user screens. All BAC math is BACKit (via NightTracker);
/// all time comes from the injected Clock.
@MainActor
final class AppModel: ObservableObject {
    enum Phase { case loading, onboarding, home }

    @Published var phase: Phase = .loading
    @Published private(set) var estimate: BACEstimate?
    @Published private(set) var night: Night?
    @Published private(set) var drinks: [LoggedDrink] = []
    @Published private(set) var isEnded = false
    @Published var errorMessage: String?

    /// Chosen by the `-replayDir <path>` launch flag; otherwise the live function is used.
    let analyzerMode = AnalyzerMode.from(arguments: ProcessInfo.processInfo.arguments)

    private let store: PartyStore
    private let clock: Clock
    private var profile: Profile?
    private var tracker: NightTracker?
    private var nightId: String?
    private var timer: Timer?

    init(store: PartyStore, clock: Clock = SystemClock()) {
        self.store = store
        self.clock = clock
    }

    // MARK: launch / refresh

    func load() async {
        do {
            guard let p = try await store.loadProfile() else { phase = .onboarding; return }
            profile = p
            if let latest = try await store.loadLatestNight() {
                nightId = latest.id
                drinks = latest.drinks
                tracker = makeTracker(p, night: latest.night, drinks: latest.drinks)
            } else {
                tracker = makeTracker(p, night: nil, drinks: [])
            }
            phase = .home
            await refresh()
            startTimer()
        } catch {
            errorMessage = "Could not load your data: \(error.localizedDescription)"
            phase = .onboarding
        }
    }

    /// App open and timer tick: end an inactive night, recompute the label.
    func refresh() async {
        guard let tracker else { return }
        let before = tracker.night
        tracker.evaluateInactivity()
        publish(from: tracker)
        if tracker.night != before, let id = nightId, let n = tracker.night {
            await persistNight(id: id, night: n)   // writes endedAt = last + 6 h
        }
    }

    // MARK: onboarding

    func completeOnboarding(weightText: String, sex: Sex) async {
        guard let w = ProfileInput.parseWeightLbs(weightText) else {
            errorMessage = "Enter a weight in pounds greater than zero."
            return
        }
        let p = Profile(weightLbs: w, sex: sex)
        do {
            try await store.saveProfile(p)
            profile = p
            tracker = makeTracker(p, night: nil, drinks: [])
            drinks = []
            errorMessage = nil
            phase = .home
            await refresh()
            startTimer()
        } catch {
            errorMessage = "Could not save your profile: \(error.localizedDescription)"
        }
    }

    // MARK: nights and drinks

    var hasActiveNight: Bool { tracker?.isActive ?? false }

    func startNight(hoursAgo: Double = 0) async {
        guard let tracker else { return }
        do {
            try tracker.startNight(startedAt: clock.now.addingTimeInterval(-hoursAgo * 3600))
            let id = UUID().uuidString
            nightId = id
            drinks = []
            publish(from: tracker)
            if let n = tracker.night { await persistNight(id: id, night: n) }
        } catch {
            errorMessage = "Could not start the night: \(describe(error))"
        }
    }

    /// Logs a manually entered drink. If there is no active night, the caller asks "Start tonight?" first.
    func logDrink(name: String, drinkType: String, sizeMl: Double?, abvPercent: Double?,
                  standardDrink: Bool, hoursAgo: Double = 0) async -> Bool {
        let draft: DrinkDraft
        if standardDrink {
            var d = DrinkLogging.unsureDraft()
            d.name = name; d.drinkType = drinkType
            draft = d
        } else if let s = sizeMl, let a = abvPercent {
            draft = DrinkDraft(name: name, drinkType: drinkType, sizeMl: s, abvPercent: a,
                               grams: BACKit.grams(sizeMl: s, abvPercent: a), gramsBasis: .user, flag: .none)
        } else { errorMessage = "Enter a size and ABV, or choose one standard drink."; return false }
        return await logDraft(draft, hoursAgo: hoursAgo)
    }

    /// Logs a drink from the photo flow or manual entry. `draft.sizeMl` is the volume drunk and
    /// `draft.grams` already came from BACKit.grams (or the 14 g standard drink).
    /// A zero-gram drink (non-alcoholic) is recorded on the night without touching the BAC
    /// tracker, which rejects non-positive grams. Callers start a night first if none is active.
    func logDraft(_ draft: DrinkDraft, hoursAgo: Double = 0) async -> Bool {
        guard let tracker, let id = nightId else { return false }
        let time = clock.now.addingTimeInterval(-hoursAgo * 3600)
        if draft.grams > 0 {
            do {
                try tracker.logDrink(grams: draft.grams, at: time)
            } catch {
                errorMessage = "Could not log the drink: \(describe(error))"
                return false
            }
        } else if !tracker.isActive {
            errorMessage = "This drink has no alcohol, so there is nothing to log."
            return false
        }
        let drink = LoggedDrink(id: UUID().uuidString, time: time, name: draft.name, drinkType: draft.drinkType,
                                sizeMl: draft.sizeMl, abvPercent: draft.abvPercent,
                                grams: draft.grams, gramsBasis: draft.gramsBasis, flag: draft.flag)
        drinks.append(drink)
        publish(from: tracker)
        do {
            try await store.saveDrink(nightId: id, drink: drink)
            if draft.grams > 0, let n = tracker.night { try await store.saveNight(id: id, night: n, snapshot: snapshot()) }
            errorMessage = nil
        } catch {
            errorMessage = "Drink logged here but not saved: \(error.localizedDescription)"
        }
        return true
    }

    // MARK: timer

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    // MARK: helpers

    private func makeTracker(_ p: Profile, night: Night?, drinks: [LoggedDrink]) -> NightTracker {
        NightTracker(clock: clock, weightLbs: p.weightLbs, sex: p.sex, night: night,
                     drinks: drinks.map { DrinkEvent(time: $0.time, grams: $0.grams) })
    }

    private func publish(from tracker: NightTracker) {
        night = tracker.night
        isEnded = tracker.isEnded
        estimate = try? tracker.estimate()
    }

    private func snapshot() -> (bac: Double, asOf: Date) { (estimate?.bac ?? 0, clock.now) }

    private func persistNight(id: String, night: Night) async {
        do { try await store.saveNight(id: id, night: night, snapshot: snapshot()) }
        catch { errorMessage = "Could not save the night: \(error.localizedDescription)" }
    }

    private func describe(_ error: Error) -> String {
        switch error as? NightError {
        case .noActiveNight: return "there is no active night."
        case .drinkInFuture: return "a drink time can't be in the future."
        case .drinkTooOld: return "a drink can be at most 6 hours back."
        case .drinkBeforeNightStart: return "a drink can't be before the night started."
        case .nightAlreadyActive: return "a night is already active."
        case .startInFuture: return "the start can't be in the future."
        case .startTooEarly: return "the start can be at most 6 hours back."
        case .invalidGrams: return "the amount of alcohol must be positive."
        case nil: return error.localizedDescription
        }
    }
}
