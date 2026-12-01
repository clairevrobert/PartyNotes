import SwiftUI
import TrophyKit

/// Earned trophies with how many times each was earned ("The Hydro Homie x3"). Used on your own
/// profile and on a friend's profile; the rules let you and your friends read these documents.
struct TrophiesSection: View {
    let uid: String
    @State private var earned: [(id: TrophyId, count: Int)] = []
    @State private var loaded = false
    @State private var failed = false

    var body: some View {
        Section {
            if failed {
                Text("Could not load trophies.").foregroundStyle(.secondary).font(.footnote).nightRow()
            } else if loaded && earned.isEmpty {
                Text("No trophies yet").foregroundStyle(.secondary).nightRow()
                    .accessibilityIdentifier("noTrophies")
            }
            ForEach(earned, id: \.id) { t in
                HStack(spacing: 12) {
                    Image(systemName: Self.icon(t.id)).foregroundStyle(Theme.amber).frame(width: 28)
                    Text(Trophies.label(t.id, count: t.count)).font(.headline)
                        .accessibilityIdentifier("trophy-\(t.id.rawValue)")
                    Spacer()
                }
                .nightRow()
            }
        } header: { Text("Trophies") }
        .accessibilityIdentifier("trophiesSection")
        .task(id: uid) { await load() }
    }

    private func load() async {
        do {
            let awards = try await FriendsStore().trophies(uid: uid)
            let counts = Trophies.counts(awards.compactMap { TrophyId(rawValue: $0.trophyId) })
            earned = counts.map { (id: $0.key, count: $0.value) }
                .sorted { $0.count != $1.count ? $0.count > $1.count : Trophies.title($0.id) < Trophies.title($1.id) }
            failed = false
        } catch { failed = true }
        loaded = true
    }

    static func icon(_ id: TrophyId) -> String {
        switch id {
        case .untouchedLiver: return "leaf.fill"
        case .hydroHomie: return "drop.fill"
        case .buzzingForJoy: return "sparkles"
        case .goldilocksZone: return "thermometer.medium"
        case .heavyweightChampion: return "dumbbell.fill"
        case .speedrunner: return "bolt.fill"
        case .earlyCheckout: return "door.left.hand.open"
        case .cinderellaAward: return "moon.stars.fill"
        case .lastCallLegend: return "bell.fill"
        }
    }
}
