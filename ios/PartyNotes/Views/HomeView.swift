import SwiftUI
import AnalysisKit
import BACKit

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @Binding var selectedTab: AppTab
    @State private var showLog = false
    @State private var showPhoto = false
    @State private var showStart = false
    @State private var confirmEnd = false

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Text(labelText)
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(levelColor)
                        .neonGlow(levelColor, radius: 16)
                        .accessibilityIdentifier("levelLabel")
                    if let e = model.estimate {
                        Text(String(format: "%.3f%% BAC", e.bac))
                            .font(.title3.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.white)
                            .accessibilityIdentifier("bacValue")
                        Text(zeroText(e))
                            .foregroundStyle(.white.opacity(0.65))
                            .accessibilityIdentifier("timeToZero")
                    }
                    if model.isEnded {
                        Text("Night ended. Your level keeps falling.")
                            .font(.footnote).foregroundStyle(.white.opacity(0.65))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(levelColor.opacity(0.10))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(levelColor.opacity(0.6), lineWidth: 1.5))
                )
                .plainRow()
            }
            if let message = model.errorMessage {
                Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow()
            }
            Section {
                if model.hasActiveNight {
                    // Logging exists only while a night is running (CONTRACTS "Logging a drink with no active night").
                    Button("Log a drink") { showLog = true }
                        .buttonStyle(GhostButtonStyle(color: Theme.pink))
                        .accessibilityIdentifier("logButton")
                    Button("Log from a photo") { showPhoto = true }
                        .buttonStyle(GhostButtonStyle(color: Theme.cyan))
                        .accessibilityIdentifier("photoLogButton")
                } else {
                    Button("Start the Night") { showStart = true }
                        .buttonStyle(NeonButtonStyle())
                        .accessibilityIdentifier("startNightButton")
                }
                Button("PartyCircle") { selectedTab = .people }
                    .buttonStyle(model.hasActiveNight ? AnyButtonStyle(GhostButtonStyle(color: Theme.violet))
                                                      : AnyButtonStyle(NeonButtonStyle()))
                    .accessibilityIdentifier("partyLink")
            }
            .plainRow()
            if !model.drinks.isEmpty || model.hasActiveNight {
                Section("Tonight's drinks") {
                    if model.drinks.isEmpty { Text("No drinks yet").foregroundStyle(.secondary).nightRow() }
                    ForEach(model.drinks) { d in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(d.name)
                                Text(d.time, style: .time).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if d.flag == .unsure { Pill(text: "Unsure") }
                            if d.flag == .lowConfidence { Pill(text: "Low confidence") }
                            Text(String(format: "%.0f g", d.grams)).foregroundStyle(Theme.cyan)
                        }
                        .nightRow()
                    }
                }
            }
            if model.hasActiveNight || model.canCheckIn || model.checkedInAt != nil {
                Section("Tonight") {
                    if model.hasActiveNight {
                        Button("End the night", role: .destructive) { confirmEnd = true }
                            .accessibilityIdentifier("endNightButton")
                            .nightRow()
                    }
                    if model.canCheckIn {
                        Button("I'm home safe") { Task { await model.checkIn() } }
                            .buttonStyle(GhostButtonStyle(color: Theme.lime))
                            .plainRow()
                            .accessibilityIdentifier("checkInButton")
                    } else if model.checkedInAt != nil {
                        Label("Checked in: home safe", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.lime)
                            .accessibilityIdentifier("checkedInLabel")
                            .nightRow()
                    }
                }
            }
        }
        .nightScreen()
        .navigationTitle("PartyNotes")
        .sheet(isPresented: $showLog) { LogDrinkView() }
        .sheet(isPresented: $showStart) { StartNightView(circle: model.circle) }
        .confirmationDialog("End the night?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End the night", role: .destructive) { Task { await model.endNight() } }
        } message: { Text("It ends in every party you shared it with. Your level keeps falling.") }
        .sheet(isPresented: $showPhoto) {
            PhotoLogView(mode: model.analyzerMode, onManualEntry: { showLog = true })
        }
        .onAppear { Task { await model.refresh() } }
    }

    private var levelColor: Color { Theme.color(for: model.estimate?.label ?? .sober) }

    private var labelText: String {
        switch model.estimate?.label ?? .sober {
        case .sober: return "Sober"
        case .buzzed: return "Buzzed"
        case .tipsy: return "Tipsy"
        case .drunk: return "Drunk"
        case .veryDrunk: return "Very drunk"
        case .blackoutRisk: return "Blackout risk"
        case .dangerous: return "Dangerous"
        }
    }

    private func zeroText(_ e: BACEstimate) -> String {
        guard e.hoursUntilZero > 0 else { return "At zero" }
        let minutes = Int((e.hoursUntilZero * 60).rounded(.up))
        return "About \(minutes / 60) h \(minutes % 60) min to zero"
    }
}

/// Lets one Button pick between two button styles.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: ButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
