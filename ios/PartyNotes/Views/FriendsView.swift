import SwiftUI
import BACKit

/// Find a friend by exact username, answer requests and invites, see friends.
struct FriendsView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var friends: FriendsModel

    var body: some View {
        List {
            if let m = friends.message {
                Text(m).font(.footnote).foregroundStyle(Theme.cyan).plainRow().accessibilityIdentifier("friendsMessage")
            }

            if !friends.invites.isEmpty {
                Section("Party invites") {
                    ForEach(friends.invites) { inv in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(inv.fromName) invited you")
                                Text(inv.circleName ?? "Party \(inv.circleId)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Join") { Task { await friends.acceptInvite(inv) } }
                                .buttonStyle(.borderedProminent).tint(Theme.pink)
                                .accessibilityIdentifier("joinInviteButton")
                            Button("No") { Task { await friends.declineInvite(inv) } }.buttonStyle(.bordered)
                        }
                        .nightRow()
                    }
                }
            }
            if !friends.incoming.isEmpty {
                Section("Friend requests") {
                    ForEach(friends.incoming) { p in
                        HStack {
                            PersonRow(person: p)
                            Spacer()
                            Button("Accept") { Task { await friends.accept(p) } }
                                .buttonStyle(.borderedProminent).tint(Theme.pink)
                                .accessibilityIdentifier("acceptRequestButton")
                            Button("Decline") { Task { await friends.decline(p) } }.buttonStyle(.bordered)
                        }
                        .nightRow()
                    }
                }
            }
            Section("Friends") {
                if friends.friends.isEmpty { Text("No friends yet").foregroundStyle(.secondary).nightRow() }
                ForEach(friends.friends) { p in
                    NavigationLink { FriendProfileView(person: p) } label: { PersonRow(person: p) }
                        .swipeActions { Button("Unfriend", role: .destructive) { Task { await friends.unfriend(p) } } }
                        .nightRow()
                        .accessibilityIdentifier("friend-\(p.username)")
                }
            }
        }
        .nightScreen()
        .navigationTitle("Friends")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink("Add Friends") { AddFriendView(friends: friends).environmentObject(model) }
                    .accessibilityIdentifier("addFriendsButton")
            }
        }
        .task { await friends.refresh() }
        .refreshable { await friends.refresh() }
        .onDisappear { friends.clearTransient() }
    }
}

/// Username search (opened by Add Friends): an exact username, never a list of users.
struct AddFriendView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var friends: FriendsModel
    @State private var query = ""

    var body: some View {
        List {
            Section {
                TextField("Friend's username", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { Task { await friends.search(query) } }
                    .accessibilityIdentifier("friendSearchField").nightRow()
                Button("Find") { Task { await friends.search(query) } }
                    .disabled(query.isEmpty)
                    .buttonStyle(GhostButtonStyle(color: Theme.cyan)).plainRow()
                    .accessibilityIdentifier("friendSearchButton")
                switch friends.searchResult {
                case .none: EmptyView()
                case .notFound:
                    Text("No one has that username.").foregroundStyle(.secondary).nightRow()
                        .accessibilityIdentifier("searchNotFound")
                case .found(let p):
                    HStack {
                        PersonRow(person: p)
                        Spacer()
                        if friends.friends.contains(p) { Pill(text: "Friends", color: Theme.lime) }
                        else if p.uid == model.uid { Pill(text: "You", color: Theme.violet) }
                        else if friends.sent.contains(p.uid) { Pill(text: "Requested", color: Theme.amber) }
                        else {
                            Button(friends.incoming.contains(p) ? "Accept" : "Add") { Task { await friends.add(p) } }
                                .buttonStyle(.borderedProminent).tint(Theme.pink)
                                .accessibilityIdentifier("addFriendButton")
                        }
                    }
                    .nightRow()
                }
            } header: { Text("Find by username") }

            if let m = friends.message {
                Text(m).font(.footnote).foregroundStyle(Theme.cyan).plainRow().accessibilityIdentifier("friendsMessage")
            }
        }
        .nightScreen()
        .navigationTitle("Add Friends")
        .onDisappear { friends.clearTransient() }
    }
}

struct PersonRow: View {
    let person: Person
    var body: some View {
        VStack(alignment: .leading) {
            Text(person.displayName).font(.headline)
            Text("@\(person.username)").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A friend's profile: only their night summaries (date, start and end, highest level).
/// Weight, sex, drinks and BAC numbers are never on this screen and not readable by friends.
struct FriendProfileView: View {
    let person: Person
    @State private var entries: [HistoryEntry] = []
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                PersonRow(person: person).nightRow()
            }
            TrophiesSection(uid: person.uid)
            Section {
                if let error { Text(error).foregroundStyle(Theme.danger).font(.footnote).nightRow() }
                else if loaded && entries.isEmpty { Text("No nights shared yet").foregroundStyle(.secondary).nightRow() }
                ForEach(entries) { e in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(e.startedAt, format: .dateTime.weekday().month().day()).font(.headline)
                            Text("\(e.startedAt.formatted(date: .omitted, time: .shortened)) to \(e.endedAt.formatted(date: .omitted, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(e.label.displayName).font(.headline).foregroundStyle(Theme.color(for: e.label))
                    }
                    .nightRow()
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("history-\(e.id)")
                }
            } header: { Text("Highest level each night") } footer: {
                Text("Friends see only the highest level and when the night happened.")
            }
        }
        .nightScreen()
        .navigationTitle(person.displayName)
        .task {
            do { entries = try await FriendsStore().history(uid: person.uid); loaded = true }
            catch { self.error = "Could not load \(person.displayName)'s nights. You may no longer be friends." ; loaded = true }
        }
    }
}

/// Invite a friend to the party you are in (any member can, while the party is under 3 days old).
struct InviteFriendView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var friends: FriendsModel
    let circleId: String

    var body: some View {
        List {
            Section {
                if friends.friends.isEmpty { Text("Add friends first").foregroundStyle(.secondary).nightRow() }
                ForEach(friends.friends) { p in
                    HStack {
                        PersonRow(person: p)
                        Spacer()
                        Button("Invite") { Task { await friends.invite(p, circleId: circleId) } }
                            .buttonStyle(.borderedProminent).tint(Theme.pink)
                            .accessibilityIdentifier("invite-\(p.username)")
                    }
                    .nightRow()
                }
            } footer: {
                if let m = friends.message { Text(m).foregroundStyle(Theme.cyan) }
            }
        }
        .nightScreen()
        .navigationTitle("Invite a friend")
        .task { await friends.refresh() }
    }
}
