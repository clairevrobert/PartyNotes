import SwiftUI
import BACKit
import FriendsKit
import NightKit
import TrophyKit

/// The Profile tab: your name and username, your level right now, your trophies, and past nights with
/// the highest level, drinks, grams and the parties each night was shared with. Built from your own data.
/// Friends see only a smaller summary of it plus your trophies. The gear opens Settings.
struct ProfileView: View {
    @EnvironmentObject var model: AppModel
    @State private var nights: [OwnNightEntry] = []
    @State private var visible: Set<String> = []   // nights friends can currently see
    @State private var circleNames: [String: String] = [:]   // party code -> its name
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.account.displayName).font(.title2.weight(.bold))
                    Text("@\(model.account.username ?? "")").foregroundStyle(.secondary)
                        .accessibilityIdentifier("profileUsername")
                    if let e = model.estimate {
                        HStack(spacing: 6) {
                            Text("Right now:").foregroundStyle(.secondary)
                            Text(MemberText.level(e.label)).fontWeight(.semibold).foregroundStyle(Theme.color(for: e.label))
                                .accessibilityIdentifier("profileLevel")
                        }
                        .padding(.top, 4)
                    }
                }
                .nightRow()
            }
            TrophiesSection(uid: model.uid)
            Section {
                if let error { Text(error).foregroundStyle(Theme.danger).font(.footnote).nightRow() }
                else if loaded && nights.isEmpty { Text("No nights yet").foregroundStyle(.secondary).nightRow() }
                ForEach(nights) { n in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(n.startedAt, format: .dateTime.weekday().month().day()).font(.headline)
                            Spacer()
                            if let label = model.peak(of: n.drinks) {
                                Text(label.displayName).font(.headline).foregroundStyle(Theme.color(for: label))
                            }
                        }
                        Text(String(format: "%d drink%@, %.0f g of alcohol", n.drinkCount, n.drinkCount == 1 ? "" : "s", n.grams))
                            .font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            if n.endedAt == nil { Pill(text: "Tonight", color: Theme.cyan) }
                            ForEach(n.circleIds, id: \.self) { Pill(text: circleNames[$0] ?? "A party circle", color: Theme.violet) }
                            if visible.contains(n.id) { Pill(text: "Friends can see", color: Theme.lime) }
                        }
                    }
                    .nightRow()
                    .swipeActions {
                        if visible.contains(n.id) {
                            Button("Hide from friends") { Task { await hide(n.id) } }.tint(Theme.amber)
                        }
                    }
                }
            } header: { Text("Your nights") } footer: {
                Text("Friends see only the highest level and when each finished night happened. Swipe a night to hide it from friends.")
            }
        }
        .nightScreen()
        .navigationTitle("Profile")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView().environmentObject(model) } label: { Image(systemName: "gearshape") }
                    .accessibilityIdentifier("settingsLink")
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            let store = FriendsStore()
            nights = try await store.ownNights(me: model.uid)
            visible = try await store.historyIds(uid: model.uid)
            await loadCircleNames()
            loaded = true
        } catch { self.error = "Could not load your nights: \(error.localizedDescription)"; loaded = true }
    }

    /// Names, not codes. The party you are in is already loaded; for others a read works only while you are
    /// still a member, so a party you left shows a generic label (the rules do not let you read it).
    private func loadCircleNames() async {
        let store = FirestoreCircleStore()
        for id in Set(nights.flatMap(\.circleIds)) {
            if let info = model.circle.info, info.id == id { circleNames[id] = info.displayName; continue }
            if let c = try? await store.loadCircle(id) { circleNames[id] = c.displayName }
            else { circleNames[id] = "A party you left" }
        }
    }

    private func hide(_ id: String) async {
        do {
            try await FriendsStore().commit([FirestoreWrite(path: "users/\(model.uid)/history/\(id)", op: .delete)])
            visible.remove(id)
        } catch { self.error = "Could not hide that night: \(error.localizedDescription)" }
    }
}

/// Sign out and rename your username.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var session: SessionModel
    @State private var newName = ""

    var body: some View {
        Form {
            Section {
                LabeledContent("Username", value: "@\(model.account.username ?? "")").nightRow()
                TextField("New username", text: $newName)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("renameField").nightRow()
                Button("Change username") { Task { await session.claimUsername(newName); newName = "" } }
                    .disabled(newName.isEmpty || session.busy)
                    .buttonStyle(GhostButtonStyle(color: Theme.cyan)).plainRow()
            } header: { Text("Username") } footer: {
                Text("Your old username is freed right away.")
            }
            if let m = session.errorMessage { Text(m).foregroundStyle(Theme.danger).font(.footnote).plainRow() }
            Section {
                Button("Sign out", role: .destructive) { session.signOut() }
                    .accessibilityIdentifier("signOutButton").nightRow()
            }
        }
        .nightScreen()
        .navigationTitle("Settings")
    }
}
