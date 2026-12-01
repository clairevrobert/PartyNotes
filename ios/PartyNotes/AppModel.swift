import Foundation
import SwiftUI
import Combine
import BACKit
import NightKit
import AnalysisKit
import FriendsKit
import TrophyKit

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
    @Published private(set) var circleIds: [String] = []
    @Published private(set) var checkedInAt: Date?
    /// The one party circle (core tier). Nil until `init` finishes.
    private(set) var circle: CircleModel!
    /// Friends, requests and invites (Stretch 1).
    private(set) var friends: FriendsModel!
    /// Public profile (username and display name). Weight and sex are never part of it.
    @Published var account: AccountInfo

    /// Chosen by the `-replayDir <path>` launch flag; otherwise the live function is used.
    let analyzerMode = AnalyzerMode.from(arguments: ProcessInfo.processInfo.arguments)

    private let store: PartyStore
    let uid: String
    private let clock: Clock
    private var profile: Profile?
    private var tracker: NightTracker?
    private var nightId: String?
    private var timer: Timer?

    init(store: PartyStore, uid: String, account: AccountInfo, circleStore: FirestoreCircleStore = FirestoreCircleStore(),
         clock: Clock = SystemClock()) {
        self.store = store
        self.uid = uid
        self.account = account
        self.clock = clock
        self.circle = CircleModel(uid: uid, store: circleStore, clock: clock, sharer: self)
        circle.onChange = { [weak self] in await self?.awardCircleTrophies() }
        self.friends = FriendsModel(uid: uid, circle: circle)
        // Circle creation and joining use the account's display name (no separate name field any more).
        if !account.displayName.isEmpty { circle.displayName = account.displayName }
    }

    // MARK: launch / refresh

    func load() async {
        do {
            guard let p = try await store.loadProfile() else { phase = .onboarding; return }
            profile = p
            if let latest = try await store.loadLatestNight() {
                nightId = latest.id
                circleIds = latest.circleIds
                checkedInAt = latest.checkedInAt
                drinks = latest.drinks
                tracker = makeTracker(p, night: latest.night, drinks: latest.drinks)
            } else {
                tracker = makeTracker(p, night: nil, drinks: [])
            }
            phase = .home
            await refresh()
            startTimer()
            await circle.start()
            await friends.refresh()
            await backfillSummaries()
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
        if tracker.night != before {
            await syncNight()   // writes endedAt = last + 6 h on the source and every mirror
        }
        await awardCircleTrophies()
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

    /// Starts a night. `share` lists the circles the user picked on the Start Night sheet;
    /// a night is never shared with a circle on its own (CONTRACTS section 3).
    func startNight(hoursAgo: Double = 0, share: [CircleInfo] = []) async {
        guard let tracker else { return }
        do {
            try tracker.startNight(startedAt: clock.now.addingTimeInterval(-hoursAgo * 3600))
            nightId = UUID().uuidString
            drinks = []
            circleIds = []
            checkedInAt = nil
            publish(from: tracker)
            await syncNight()
            for c in share { try await shareActiveNight(with: c, circleEnded: circle.isEnded) }
        } catch {
            errorMessage = "Could not start the night: \(describe(error))"
        }
    }

    /// End the Night: ends it in every circle (source and mirrors in one batch).
    func endNight() async {
        guard let tracker else { return }
        do {
            try tracker.endNight()
            publish(from: tracker)
            await syncNight()
        } catch { errorMessage = "Could not end the night: \(describe(error))" }
    }

    /// Home-safe check-in. It counts as activity while the night is open; after the night
    /// has ended it only sets checkedInAt.
    func checkIn() async {
        guard let tracker, nightId != nil else { return }
        tracker.evaluateInactivity()
        if tracker.isActive { try? tracker.recordActivity() }
        checkedInAt = clock.now
        publish(from: tracker)
        await syncNight()
    }

    var canCheckIn: Bool { night != nil && checkedInAt == nil }

    /// Share the active night with a circle: circleIds gets the code, a mirror night and all
    /// its drinks are created. Throws if the sharing guards fail.
    func shareActiveNight(with circle: CircleInfo, circleEnded: Bool) async throws {
        guard let src = source(), tracker?.isActive == true else { throw NightError.noActiveNight }
        let (updated, writes) = try NightSync.attach(src, drinks: drinks.map(record), to: circle,
                                                     ended: circleEnded, now: clock.now)
        try await store.commit(writes)
        circleIds = updated.circleIds
    }

    /// The device stops writing mirrors to a circle it was removed from or left.
    func detach(circleId: String) async {
        guard circleIds.contains(circleId) else { return }
        circleIds.removeAll { $0 == circleId }
        await syncNight()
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
        guard let tracker, nightId != nil else { return false }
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
            if let src = source() { try await store.commit(NightSync.addDrink(record(drink), to: src)) }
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

    /// The owner's night as NightKit sees it. Snapshot = the BACKit estimate as of now.
    private func source() -> NightSource? {
        guard let n = tracker?.night, let id = nightId else { return nil }
        return NightSource(id: id, ownerUid: uid, startedAt: n.startedAt, lastActivityAt: n.lastActivityAt,
                           endedAt: n.endedAt, endReason: n.endReason, checkedInAt: checkedInAt,
                           circleIds: circleIds, snapshotBAC: estimate?.bac ?? 0, snapshotAsOf: clock.now)
    }

    private func record(_ d: LoggedDrink) -> DrinkRecord {
        DrinkRecord(id: d.id, time: d.time, name: d.name, drinkType: d.drinkType, sizeMl: d.sizeMl,
                    abvPercent: d.abvPercent, flag: d.flag.rawValue, photoPath: nil,
                    gramsBasis: d.gramsBasis.rawValue, grams: d.grams)
    }

    /// The night's writes, plus (once it has ended) its friends-readable summary in the SAME batch.
    /// The rules accept a summary only for an ended night, checked after the batch.
    private func syncNight() async {
        guard let src = source() else { return }
        let trophies = await personalTrophyWrites(for: src)
        do { try await store.commit(NightSync.nightWrites(src) + summaryWrites(for: src, drinks: drinks) + trophies) }
        catch { errorMessage = "Could not save the night: \(error.localizedDescription)" }
    }

    private func summaryWrites(for src: NightSource, drinks: [LoggedDrink]) -> [FirestoreWrite] {
        guard let ended = src.endedAt, let peak = peak(of: drinks.map { SummaryDrink(time: $0.time, grams: $0.grams) }) else { return [] }
        return [NightSummaries.historyWrite(uid: uid, nightId: src.id, startedAt: src.startedAt, endedAt: ended, peak: peak)]
    }

    /// The four personal trophies, in the same batch as the end-of-night write. Existing awards are read
    /// first and skipped, so a later write to an ended night (check-in) cannot repeat a create.
    /// If that read fails, no trophy is written this time.
    private func personalTrophyWrites(for src: NightSource) async -> [FirestoreWrite] {
        guard let ended = src.endedAt, let reason = src.endReason,
              let peak = peak(of: drinks.map { SummaryDrink(time: $0.time, grams: $0.grams) }),
              let existing = try? await FriendsStore().trophyAwardIds(uid: uid) else { return [] }
        let won = Trophies.personal(PersonalNight(startedAt: src.startedAt, endedAt: ended, endReason: reason, peak: peak,
                                                  alcoholicDrinkCount: drinks.filter { $0.grams > 0 }.count),
                                    timeZone: .current)
        return Trophies.awardWrites(uid: uid, nightId: src.id, trophies: won, existingAwardIds: existing)
    }

    private var circleTrophiesDone: Set<String> = []   // night ids already evaluated on this device
    private var circleAwarding = false

    /// Circle trophies, once the circle has ended: this device writes only its own (CONTRACTS "Stretch 1b").
    /// After they are written, the ended circle is left, so People goes back to Create/Join. If awarding
    /// fails, the ended circle stays on screen and the next refresh tries again.
    private func awardCircleTrophies() async {
        guard circle.state == .active, circle.isEnded, !circleAwarding else { return }
        circleAwarding = true
        defer { circleAwarding = false }
        if circle.hasNoOwnNight { await circle.resetEnded(); return }   // nothing to award
        guard let result = circle.circleTrophies() else { return }   // member drinks still loading
        if !circleTrophiesDone.contains(result.nightId) {
            do {
                let fs = FriendsStore()
                let writes = Trophies.awardWrites(uid: uid, nightId: result.nightId, trophies: result.trophies,
                                                  existingAwardIds: try await fs.trophyAwardIds(uid: uid))
                if !writes.isEmpty { try await fs.commit(writes) }
                circleTrophiesDone.insert(result.nightId)
            } catch { return }   // try again on the next refresh
        }
        await circle.resetEnded()
    }

    /// Highest level a night reached, from the saved profile. Nil until onboarding is done.
    func peak(of drinks: [SummaryDrink]) -> BACLabel? {
        guard let p = profile else { return nil }
        return NightSummaries.peakLabel(weightLbs: p.weightLbs, sex: p.sex, drinks: drinks)
    }

    /// First app open after this tier: write a summary for every ended night that has none.
    /// Runs once per account on this device, so a night the owner hid later is not written back.
    private func backfillSummaries() async {
        let key = "summariesBackfilled.\(uid)"
        guard !UserDefaults.standard.bool(forKey: key), profile != nil else { return }
        let fs = FriendsStore()
        do {
            let nights = try await fs.ownNights(me: uid).filter { $0.endedAt != nil }
            let missing = Set(NightSummaries.missing(endedNightIds: nights.map(\.id),
                                                     existing: try await fs.historyIds(uid: uid)))
            let writes: [FirestoreWrite] = nights.filter { missing.contains($0.id) }.compactMap { n in
                guard let ended = n.endedAt, let label = peak(of: n.drinks) else { return nil }
                return NightSummaries.historyWrite(uid: uid, nightId: n.id, startedAt: n.startedAt, endedAt: ended, peak: label)
            }
            if !writes.isEmpty { try await fs.commit(writes) }
            UserDefaults.standard.set(true, forKey: key)
        } catch { /* try again next launch */ }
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

extension AppModel: NightSharing {
    var activeNightStartedAt: Date? { hasActiveNight ? night?.startedAt : nil }
}
