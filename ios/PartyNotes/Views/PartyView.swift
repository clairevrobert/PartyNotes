import SwiftUI
import BACKit
import NightKit

/// The one party circle: create or join, then the members' levels and drinks.
/// Members see the level label and time to zero, never a BAC number (Claire, Dec 1).
struct PartyView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var circle: CircleModel
    @State private var codeText = ""
    @State private var confirmLeave = false
    @State private var memberToRemove: MemberInfo?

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
        .navigationTitle("Party")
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

    // MARK: no party yet

    @ViewBuilder private var setupSections: some View {
        Section("Your name") {
            TextField("Name shown to the party", text: $circle.displayName)
                .accessibilityIdentifier("partyNameField")
                .nightRow()
        }
        Section("Start a party") {
            Button("Create a party") { Task { await circle.create() } }
                .buttonStyle(NeonButtonStyle())
                .plainRow()
                .accessibilityIdentifier("createPartyButton")
        }
        Section("Join with a code") {
            TextField("Party code", text: $codeText)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .nightRow()
                .accessibilityIdentifier("joinCodeField")
            Button("Join") { Task { await circle.join(codeText: codeText) } }
                .disabled(codeText.trimmingCharacters(in: .whitespaces).isEmpty)
                .buttonStyle(GhostButtonStyle(color: Theme.cyan))
                .plainRow()
                .accessibilityIdentifier("joinPartyButton")
        }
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

    // MARK: in a party

    @ViewBuilder private var activeSections: some View {
        Section {
            if let info = circle.info {
                LabeledContent("Party code") {
                    Text(info.id).font(.title3.monospaced().weight(.bold)).textSelection(.enabled)
                        .foregroundStyle(Theme.cyan)
                        .accessibilityIdentifier("partyCode")
                }
                .nightRow()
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
            if let info = circle.info {
                NavigationLink("Invite a friend") { InviteFriendView(friends: model.friends, circleId: info.id).environmentObject(model) }
                    .accessibilityIdentifier("inviteFriendLink")
                    .nightRow()
            }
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
                MemberRow(card: card, display: circle.display(card), isMe: card.id == model.uid)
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

private struct MemberRow: View {
    let card: CircleModel.Card
    let display: MemberDisplay?
    let isMe: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(isMe ? "\(card.name) (you)" : card.name).font(.headline)
                Spacer()
                if let d = display { Text(Self.text(d.label)).font(.headline).foregroundStyle(Theme.color(for: d.label)) }
            }
            if let d = display {
                HStack(spacing: 8) {
                    Text(d.isEnded ? "Night ended" : "Out tonight")
                    if d.hoursUntilZero > 0 { Text(Self.zero(d.hoursUntilZero)) }
                    if d.checkedIn { Label("Home safe", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.lime) }
                }
                .font(.caption).foregroundStyle(.secondary)
                ForEach(Array(d.drinks.enumerated()), id: \.offset) { _, drink in
                    HStack {
                        Text(drink.isWater ? "\(drink.name) (water)" : drink.name).font(.subheadline)
                        Spacer()
                        if let badge = Self.badge(drink.flag) { Pill(text: badge) }
                    }
                }
            } else {
                Text("No night shared yet").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("member-\(card.name)")
    }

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

    static func text(_ l: BACLabel) -> String {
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
