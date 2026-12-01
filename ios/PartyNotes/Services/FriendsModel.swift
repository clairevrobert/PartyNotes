import Foundation
import SwiftUI
import Combine
import FriendsKit
import NightKit

/// Friends, requests and invites for the signed-in person. Rules live in FriendsKit; this class
/// reads Firestore through FriendsStore and sends FriendsKit's write lists as one batch each.
@MainActor
final class FriendsModel: ObservableObject {
    enum SearchResult: Equatable { case none, notFound, found(Person) }

    @Published private(set) var friends: [Person] = []
    @Published private(set) var incoming: [Person] = []
    @Published private(set) var invites: [InviteInfo] = []
    @Published private(set) var searchResult: SearchResult = .none
    @Published private(set) var sent: Set<String> = []   // requests sent in this session
    @Published var message: String?

    private let uid: String
    private let store = FriendsStore()
    private unowned let circle: CircleModel

    init(uid: String, circle: CircleModel) { self.uid = uid; self.circle = circle }

    /// Forget the last result and message when the person leaves the screen they belong to.
    func clearTransient() { message = nil; searchResult = .none }

    func refresh() async {
        do {
            let friendIds = try await store.friendUids(me: uid)
            let requestIds = try await store.incomingRequestUids(me: uid)
            let inviteRows = try await store.invites(me: uid)
            friends = try await people(friendIds)
            incoming = try await people(requestIds)
            var list: [InviteInfo] = []
            for row in inviteRows {
                let name = (try? await store.person(uid: row.fromUid))??.displayName ?? "A friend"
                list.append(InviteInfo(circleId: row.circleId, fromUid: row.fromUid, fromName: name, circleName: row.circleName))
            }
            invites = list
        } catch { message = "Could not load friends: \(error.localizedDescription)" }
    }

    func search(_ raw: String) async {
        message = nil
        let name = Username.normalize(raw)
        if let problem = Username.validate(name) {
            searchResult = .none
            message = AccountError.invalidUsername(problem).localizedDescription
            return
        }
        do {
            if let p = try await store.lookup(username: name) { searchResult = .found(p) }
            else { searchResult = .notFound }
        } catch { searchResult = .none; message = "Search failed: \(error.localizedDescription)" }
    }

    /// Add friend: sends a request, or accepts if they already asked me (crossing requests count as an accept).
    func add(_ person: Person) async {
        switch Friends.addAction(me: uid, other: person.uid, friends: Set(friends.map(\.uid)),
                                 incomingFrom: Set(incoming.map(\.uid))) {
        case .cannotAddSelf: message = "That is you."
        case .alreadyFriends: message = "You are already friends."
        case .acceptTheirRequest: await accept(person)
        case .sendRequest:
            do {
                try await store.commit([Friends.requestWrite(from: uid, to: person.uid)])
                sent.insert(person.uid)
                message = "Request sent to \(person.displayName)."
            } catch {
                message = BatchWriter.isPermissionDenied(error)
                    ? "Could not send. A request may already be waiting." : "Could not send: \(error.localizedDescription)"
            }
        }
    }

    /// Always clears a request I may have sent them too: deleting a missing request is allowed.
    func accept(_ person: Person) async {
        await send(Friends.acceptWrites(me: uid, other: person.uid, theyAlsoSentMe: true), "accept")
    }
    func decline(_ person: Person) async { await send([Friends.declineWrite(me: uid, from: person.uid)], "decline") }
    func unfriend(_ person: Person) async { await send([Friends.unfriendWrite(uid, person.uid)], "unfriend") }

    /// Any party member can invite a friend while the party is under 3 days old.
    func invite(_ person: Person, circleId: String) async {
        do {
            try await store.commit([Invites.inviteWrite(from: uid, to: person.uid, circleId: circleId,
                                                        circleName: circle.info?.id == circleId ? circle.info?.name : nil)])
            message = "Invited \(person.displayName)."
        } catch {
            message = BatchWriter.isPermissionDenied(error)
                ? "Could not invite. The party may be over 3 days old, or already invited them."
                : "Could not invite: \(error.localizedDescription)"
        }
    }

    /// Joining uses the normal join rule, so a removed person still cannot rejoin.
    func acceptInvite(_ invite: InviteInfo) async {
        await circle.join(codeText: invite.circleId)
        if circle.info?.id == invite.circleId {
            await send([Invites.deleteWrite(me: uid, circleId: invite.circleId)], "clear the invite")
        }
    }
    func declineInvite(_ invite: InviteInfo) async {
        await send([Invites.deleteWrite(me: uid, circleId: invite.circleId)], "decline")
    }

    private func send(_ writes: [FirestoreWrite], _ what: String) async {
        do { try await store.commit(writes); await refresh() }
        catch { message = "Could not \(what): \(error.localizedDescription)" }
    }

    private func people(_ ids: [String]) async throws -> [Person] {
        var out: [Person] = []
        for id in ids { if let p = try await store.person(uid: id) { out.append(p) } }
        return out.sorted { $0.displayName.lowercased() < $1.displayName.lowercased() }
    }
}
