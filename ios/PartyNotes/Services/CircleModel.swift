import Foundation
import SwiftUI
import Combine
import FirebaseFirestore
import BACKit
import NightKit
import TrophyKit

/// What the circle needs from the owner's own night. AppModel implements it.
@MainActor
protocol NightSharing: AnyObject {
    var activeNightStartedAt: Date? { get }
    func shareActiveNight(with circle: CircleInfo, circleEnded: Bool) async throws
    func detach(circleId: String) async
}

/// The one party circle (core tier). Rules and mirror contents come from NightKit; this class
/// only talks to Firestore and holds what the screens show. No weight or sex is read here.
@MainActor
final class CircleModel: ObservableObject {
    enum State: Equatable { case none, active, removed }

    struct Card: Identifiable {
        let id: String            // uid
        let name: String
        let night: NightSource?
        let drinks: [DrinkRecord]
    }

    @Published private(set) var state: State = .none
    @Published private(set) var info: CircleInfo?
    @Published private(set) var members: [MemberInfo] = []
    @Published private(set) var now: Date
    @Published var errorMessage: String?
    @Published var displayName: String {
        didSet { UserDefaults.standard.set(displayName, forKey: "displayName") }
    }

    private let uid: String
    private let store: FirestoreCircleStore
    private let clock: Clock
    private weak var sharer: NightSharing?
    private var latestNight: [String: NightSource] = [:]   // owner uid -> most recent mirror night
    private var drinksByNight: [String: [DrinkRecord]] = [:]
    private var listeners: [ListenerRegistration] = []
    private var drinkListeners: [String: ListenerRegistration] = [:]
    private var timer: Timer?

    init(uid: String, store: FirestoreCircleStore, clock: Clock, sharer: NightSharing) {
        self.uid = uid
        self.store = store
        self.clock = clock
        self.sharer = sharer
        self.now = clock.now
        let args = ProcessInfo.processInfo.arguments
        let launchName = args.firstIndex(of: "-displayName").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        self.displayName = launchName ?? UserDefaults.standard.string(forKey: "displayName") ?? ""
    }

    private var codeKey: String { "circle.\(uid)" }

    // MARK: derived

    var isCreator: Bool { info?.creatorUid == uid }

    /// Derived, never stored (CONTRACTS section 3 "Circle end").
    var isEnded: Bool {
        guard let info else { return false }
        return CircleRules.isEnded(
            circle: info,
            memberNights: latestNight.values.map { MemberNight(uid: $0.ownerUid, lastActivityAt: $0.lastActivityAt, endedAt: $0.endedAt) },
            members: Set(members.map(\.id)), removed: [], now: now)
    }

    var cards: [Card] {
        members.map { m in
            let n = latestNight[m.id]
            return Card(id: m.id, name: m.displayName, night: n, drinks: n.flatMap { drinksByNight[$0.id] } ?? [])
        }
    }

    /// Circle trophies this device's own night wins, with that night's id. Nil until the circle has
    /// ended and every member night's drinks have loaded (otherwise a half-loaded list could pick a wrong winner).
    func circleTrophies() -> (nightId: String, trophies: Set<TrophyId>)? {
        guard state == .active, let info, isEnded, let mine = latestNight[uid],
              latestNight.values.allSatisfy({ drinksByNight[$0.id] != nil }) else { return nil }
        let nights = latestNight.values.map { CircleMemberNight(night: $0, drinks: drinksByNight[$0.id] ?? []) }
        return (mine.id, Trophies.circleAwards(for: uid, circle: info, members: nights,
                                               memberUids: Set(members.map(\.id)), removed: [], now: now))
    }

    var totals: GroupTotals { CircleView.totals(cards.flatMap(\.drinks)) }

    /// Offered on the Start Night sheet and "Share tonight".
    func canShare(nightStartedAt: Date) -> Bool {
        guard state == .active, let info else { return false }
        return CircleRules.canShare(nightStartedAt: nightStartedAt, circle: info, ended: isEnded, now: now)
    }

    func display(_ card: Card) -> MemberDisplay? {
        card.night.map { CircleView.display(night: $0, drinks: card.drinks, now: now) }
    }

    // MARK: lifecycle

    func start() async {
        startTimer()
        if let code = UserDefaults.standard.string(forKey: codeKey) { await open(code, previouslyMember: true) }
    }

    /// `circleName` is the optional custom name; blank or nil gives "<your name>’s Party Circle".
    func create(circleName: String? = nil) async {
        guard let name = cleanName() else { return }
        errorMessage = nil
        do {
            try await store.writeProfileName(uid: uid, displayName: name)
            var rng = SystemRandomNumberGenerator()
            for _ in 0..<5 {
                let code = CircleRules.generateCode(using: &rng)
                do {
                    try await BatchWriter.commit(CircleRules.create(code: code, creatorUid: uid, displayName: name, name: circleName))
                    await open(code, previouslyMember: false)
                    await shareActiveNightIfAny()
                    return
                } catch where BatchWriter.isPermissionDenied(error) { continue }   // code already used
            }
            errorMessage = "Could not create a party. Try again."
        } catch { errorMessage = "Could not create a party: \(error.localizedDescription)" }
    }

    func join(codeText: String) async {
        guard let name = cleanName() else { return }
        let code = CircleRules.normalizeCode(codeText)
        guard code.count == CircleRules.codeLength, code.allSatisfy({ CircleRules.codeAlphabet.contains($0) }) else {
            errorMessage = "A party code is \(CircleRules.codeLength) letters and numbers."
            return
        }
        errorMessage = nil
        do {
            try await store.writeProfileName(uid: uid, displayName: name)
            let writes = try CircleRules.join(circleId: code, uid: uid, displayName: name,
                                              knownCircle: nil, removed: false, ended: false, now: clock.now)
            try await BatchWriter.commit(writes)
            await open(code, previouslyMember: false)
            await shareActiveNightIfAny()
        } catch {
            errorMessage = BatchWriter.isPermissionDenied(error)
                ? "That code did not work. It may be wrong, ended, or you were removed."
                : "Could not join: \(error.localizedDescription)"
        }
    }

    /// Creator only.
    func remove(_ member: MemberInfo) async {
        guard let info else { return }
        do {
            try await BatchWriter.commit(CircleRules.remove(circle: info, actor: uid, target: member.id, now: clock.now))
        } catch { errorMessage = "Could not remove \(member.displayName): \(error.localizedDescription)" }
    }

    func leave() async {
        guard let info else { return }
        do {
            try await BatchWriter.commit(CircleRules.leave(circleId: info.id, uid: uid))
            await sharer?.detach(circleId: info.id)
            forget()
        } catch { errorMessage = "Could not leave: \(error.localizedDescription)" }
    }

    /// "Share tonight": for a circle that has not ended.
    func shareTonight() async {
        await shareActiveNightIfAny(report: true)
    }

    func acknowledgeRemoval() { forget() }

    /// Called after the members, nights or drinks change, so the app can award circle trophies and
    /// then leave an ended circle (set by AppModel).
    var onChange: (@MainActor () async -> Void)?

    /// True when this device has no night in the circle, so there is nothing to award.
    var hasNoOwnNight: Bool { latestNight[uid] == nil }

    /// An ended circle goes back to the Create/Join screen. After a night of mine, this only forgets it
    /// on this device; the member document stays, so the other members' trophy counts still include me.
    /// With no night of mine (for example a code or invite for a circle that had already ended), I leave
    /// it at once and say so.
    func resetEnded() async {
        guard state == .active, isEnded else { return }
        if hasNoOwnNight {
            await leave()
            errorMessage = "That party has already ended."
        } else {
            forget()
        }
    }

    // MARK: private

    private func cleanName() -> String? {
        let n = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { errorMessage = "Enter your name first."; return nil }
        return n
    }

    private func open(_ code: String, previouslyMember: Bool) async {
        do {
            guard let c = try await store.loadCircle(code) else { forget(); return }
            info = c
            state = .active
            UserDefaults.standard.set(code, forKey: codeKey)
            listen(code)
        } catch {
            if previouslyMember && BatchWriter.isPermissionDenied(error) { await becomeRemoved(code) }
            else { errorMessage = "Could not open the party: \(error.localizedDescription)" }
        }
    }

    private func listen(_ code: String) {
        stopListening()
        listeners.append(store.listenMembers(code) { [weak self] r in
            Task { @MainActor in
                guard let self else { return }
                switch r {
                case .success(let m): self.members = m.sorted { $0.displayName < $1.displayName }
                case .failure(let e): if BatchWriter.isPermissionDenied(e) { await self.becomeRemoved(code) }
                }
            }
        })
        listeners.append(store.listenNights(code) { [weak self] r in
            Task { @MainActor in
                guard let self, case .success(let nights) = r else { return }
                self.applyNights(nights, circle: code)
            }
        })
    }

    private func applyNights(_ nights: [NightSource], circle: String) {
        var latest: [String: NightSource] = [:]
        for n in nights where (latest[n.ownerUid]?.startedAt ?? .distantPast) < n.startedAt { latest[n.ownerUid] = n }
        latestNight = latest
        let wanted = Set(latest.values.map(\.id))
        for (id, l) in drinkListeners where !wanted.contains(id) { l.remove(); drinkListeners[id] = nil; drinksByNight[id] = nil }
        for id in wanted where drinkListeners[id] == nil {
            drinkListeners[id] = store.listenDrinks(circle: circle, nightId: id) { [weak self] r in
                Task { @MainActor in
                    if case .success(let d) = r {
                        self?.drinksByNight[id] = d; self?.objectWillChange.send()
                        await self?.onChange?()
                    }
                }
            }
        }
        objectWillChange.send()
        Task { await onChange?() }
    }

    private func becomeRemoved(_ code: String) async {
        stopListening()
        state = .removed
        members = []; latestNight = [:]; drinksByNight = [:]
        await sharer?.detach(circleId: code)   // stop writing mirrors to a circle we cannot reach
    }

    private func forget() {
        stopListening()
        UserDefaults.standard.removeObject(forKey: codeKey)
        state = .none; info = nil; members = []; latestNight = [:]; drinksByNight = [:]
    }

    private func stopListening() {
        listeners.forEach { $0.remove() }; listeners = []
        drinkListeners.values.forEach { $0.remove() }; drinkListeners = [:]
    }

    private func shareActiveNightIfAny(report: Bool = false) async {
        guard let sharer, let info, sharer.activeNightStartedAt != nil else {
            if report { errorMessage = "Start a night first." }
            return
        }
        do { try await sharer.shareActiveNight(with: info, circleEnded: isEnded); errorMessage = nil }
        catch { errorMessage = "Could not share tonight: this night can't be shared with this party." }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in guard let self else { return }; self.now = self.clock.now }
        }
    }
}
