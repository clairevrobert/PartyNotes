import SwiftUI
import BACKit
import NightKit

/// The People tab (Wave 3). Not in a circle: two big buttons, Create (optional custom name) and Join.
/// In a circle: its name, an Invite Friends button, then each member's name, drink count and level;
/// tap a member's name for their drink history. Friends is a button at the top right.
/// Members see the level label and time to zero, never a BAC number (Claire, Dec 1).
struct PartyView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var circle: CircleModel
    @State private var customName = ""
    @State private var showJoin = false
    @State private var confirmLeave = false
    @State private var memberToRemove: MemberInfo?
    @State private var openMember: CircleModel.Card.ID?
    @State private var showFriends = false

    var body: some View {
        List {
            switch circle.state {
            case .none: setupSections
            case .removed: removedSection
            case .active: activeSections
            }
            if let message = circle.errorMessage {
                Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow()
            }
        }
        .nightScreen()
        .navigationTitle("People")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // State-driven, so the model's updates right after sign-in cannot reset the push.
                Button("Friends") { showFriends = true }
                    .accessibilityIdentifier("friendsLink")
            }
        }
        .navigationDestination(isPresented: $showFriends) { FriendsView(friends: model.friends).environmentObject(model) }
        .navigationDestination(item: $openMember) { id in
            if let card = circle.cards.first(where: { $0.id == id }) {
                MemberDrinksView(card: card, display: circle.display(card), isMe: card.id == model.uid)
            }
        }
        .sheet(isPresented: $showJoin) { JoinCircleSheet(circle: circle) }
        .confirmationDialog("Leave this party?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { Task { await circle.leave() } }
        }
        .confirmationDialog("Remove \(memberToRemove?.displayName ?? "")?",
                            isPresented: Binding(get: { memberToRemove != nil }, set: { if !$0 { memberToRemove = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let m = memberToRemove { Task { await circle.remove(m) } }
                memberToRemove = nil
            }
        } message: { Text("They lose access to this party and cannot rejoin.") }
    }

    // MARK: not in a circle

    private var defaultName: String { CircleNaming.resolve(custom: nil, creatorName: model.account.displayName) }

    @ViewBuilder private var setupSections: some View {
        Section {
            VStack(spacing: 14) {
                TextField(defaultName, text: $customName)
                    .textInputAutocapitalization(.words)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                    .accessibilityIdentifier("circleNameField")
                Button("Create a Party Circle") { Task { await circle.create(circleName: customName) } }
                    .buttonStyle(NeonButtonStyle())
                    .accessibilityIdentifier("createPartyButton")
                Button("Join a Party Circle") { showJoin = true }
                    .buttonStyle(GhostButtonStyle(color: Theme.cyan))
                    .accessibilityIdentifier("joinPartyLink")
            }
            .padding(.vertical, 8)
        } footer: {
            Text("The name is optional. Leave it blank for \(defaultName).")
        }
        .plainRow()
    }

    @ViewBuilder private var removedSection: some View {
        Section {
            Text("You were removed from this party.")
                .accessibilityIdentifier("removedMessage")
                .nightRow()
            Button("OK") { circle.acknowledgeRemoval() }
                .buttonStyle(NeonButtonStyle())
                .plainRow()
        }
    }

    // MARK: in a circle

    @ViewBuilder private var activeSections: some View {
        Section {
            if let info = circle.info {
                VStack(alignment: .leading, spacing: 6) {
                    Text(info.displayName)
                        .font(.title2.weight(.heavy))
                        .accessibilityIdentifier("circleName")
                    if !circle.isEnded {
                        LabeledContent("Party code") {
                            Text(info.id).font(.title3.monospaced().weight(.bold)).textSelection(.enabled)
                                .foregroundStyle(Theme.cyan)
                                .accessibilityIdentifier("partyCode")
                        }
                    }
                }
                .nightRow()
                if !circle.isEnded {   // an ended party cannot take new people
                    NavigationLink {
                        InviteFriendView(friends: model.friends, circleId: info.id).environmentObject(model)
                    } label: { Label("Invite Friends", systemImage: "person.badge.plus") }
                        .accessibilityIdentifier("inviteFriendLink")
                        .nightRow()
                }
            }
            if circle.isEnded {
                Text("This party has ended. You can still see what happened.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .nightRow()
            }
            let t = circle.totals
            Text(String(format: "Group total: %.0f g of alcohol, %d drink%@", t.grams, t.drinkCount, t.drinkCount == 1 ? "" : "s"))
                .accessibilityIdentifier("groupTotals")
                .nightRow()
            if model.hasActiveNight && !model.circleIds.contains(circle.info?.id ?? "") {
                Button("Share tonight") { Task { await circle.shareTonight() } }
                    .disabled(!(model.night.map { circle.canShare(nightStartedAt: $0.startedAt) } ?? false))
                    .buttonStyle(NeonButtonStyle())
                    .plainRow()
                    .accessibilityIdentifier("shareTonightButton")
            }
        }
        Section("Members") {
            ForEach(circle.cards) { card in
                MemberRow(card: card, display: circle.display(card), isMe: card.id == model.uid) { openMember = card.id }
                    .swipeActions {
                        if circle.isCreator && card.id != model.uid {
                            Button("Remove", role: .destructive) {
                                memberToRemove = MemberInfo(id: card.id, displayName: card.name)
                            }
                        }
                    }
                    .nightRow()
            }
        }
        if !circle.isCreator {
            Section { Button("Leave party", role: .destructive) { confirmLeave = true }.nightRow() }
        }
    }
}

/// Join with a typed code (the second big button).
private struct JoinCircleSheet: View {
    @ObservedObject var circle: CircleModel
    @Environment(\.dismiss) private var dismiss
    @State private var codeText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Party code") {
                    TextField("Party code", text: $codeText)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("joinCodeField")
                        .nightRow()
                }
                if let m = circle.errorMessage { Text(m).foregroundStyle(Theme.danger).font(.footnote).plainRow() }
                Section {
                    Button("Join") { Task { await circle.join(codeText: codeText); if circle.state == .active { dismiss() } } }
                        .disabled(codeText.trimmingCharacters(in: .whitespaces).isEmpty)
                        .buttonStyle(NeonButtonStyle())
                        .accessibilityIdentifier("joinPartyButton")
                }
                .plainRow()
            }
            .nightScreen()
            .navigationTitle("Join a Party Circle")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// One member: name (tap for their drink history), drink count and level, plus status. Only the name is
/// a button, so the status texts stay separate elements.
private struct MemberRow: View {
    let card: CircleModel.Card
    let display: MemberDisplay?
    let isMe: Bool
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button(isMe ? "\(card.name) (you)" : card.name, action: open)
                    .buttonStyle(.borderless).font(.headline).foregroundStyle(Theme.cyan)
                    .accessibilityIdentifier("member-\(card.name)")
                Spacer()
                if let d = display { Text(MemberText.level(d.label)).font(.headline).foregroundStyle(Theme.color(for: d.label)) }
            }
            if let d = display {
                let count = CircleView.totals(card.drinks).drinkCount
                Text("\(count) drink\(count == 1 ? "" : "s")").font(.subheadline)
                HStack(spacing: 8) {
                    Text(d.isEnded ? "Night ended" : "Out tonight")
                    if d.hoursUntilZero > 0 { Text(MemberText.zero(d.hoursUntilZero)) }
                    if d.checkedIn { Label("Home safe", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.lime) }
                }
                .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No night shared yet").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// A member's drinks for the night (what the mirror already shows members). No BAC number.
struct MemberDrinksView: View {
    let card: CircleModel.Card
    let display: MemberDisplay?
    let isMe: Bool

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    if let d = display {
                        Text(MemberText.level(d.label)).font(.title2.weight(.bold)).foregroundStyle(Theme.color(for: d.label))
                        if d.hoursUntilZero > 0 { Text(MemberText.zero(d.hoursUntilZero)).font(.caption).foregroundStyle(.secondary) }
                    } else {
                        Text("No night shared yet").foregroundStyle(.secondary)
                    }
                }
                .nightRow()
            }
            if let d = display {
                Section("Drinks tonight") {
                    if d.drinks.isEmpty { Text("No drinks yet").foregroundStyle(.secondary).nightRow() }
                    ForEach(Array(d.drinks.enumerated()), id: \.offset) { _, drink in
                        HStack {
                            Text(drink.isWater ? "\(drink.name) (water)" : drink.name).font(.subheadline)
                            Spacer()
                            if let badge = MemberText.badge(drink.flag) { Pill(text: badge) }
                        }
                        .nightRow()
                    }
                }
            }
        }
        .nightScreen()
        .navigationTitle(isMe ? "\(card.name) (you)" : card.name)
    }
}

enum MemberText {
    /// Badge only for low_confidence and unsure (CONTRACTS section 2, rule 3).
    static func badge(_ flag: String) -> String? {
        switch flag {
        case "unsure": return "Unsure"
        case "low_confidence": return "Low confidence"
        default: return nil
        }
    }

    static func zero(_ hours: Double) -> String {
        let m = Int((hours * 60).rounded(.up))
        return "About \(m / 60) h \(m % 60) min to zero"
    }

    static func level(_ l: BACLabel) -> String {
        switch l {
        case .sober: return "Sober"
        case .buzzed: return "Buzzed"
        case .tipsy: return "Tipsy"
        case .drunk: return "Drunk"
        case .veryDrunk: return "Very drunk"
        case .blackoutRisk: return "Blackout risk"
        case .dangerous: return "Dangerous"
        }
    }
}
