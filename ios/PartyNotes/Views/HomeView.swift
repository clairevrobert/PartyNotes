import SwiftUI
import AnalysisKit
import BACKit

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var showLog = false
    @State private var showPhoto = false
    @State private var showStart = false
    @State private var confirmEnd = false

    var body: some View {
        List {
            Section {
                VStack(spacing: 6) {
                    Text(labelText)
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier("levelLabel")
                    if let e = model.estimate {
                        Text(String(format: "%.3f%% BAC", e.bac))
                            .font(.title3.monospacedDigit())
                            .accessibilityIdentifier("bacValue")
                        Text(zeroText(e))
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("timeToZero")
                    }
                    if model.isEnded {
                        Text("Night ended. Your level keeps falling.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            if let message = model.errorMessage {
                Text(message).foregroundStyle(.red).font(.footnote)
            }
            Section("Tonight's drinks") {
                if model.drinks.isEmpty { Text("No drinks yet").foregroundStyle(.secondary) }
                ForEach(model.drinks) { d in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(d.name)
                            Text(d.time, style: .time).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if d.flag == .unsure { Text("Unsure").font(.caption).foregroundStyle(.orange) }
                        if d.flag == .lowConfidence { Text("Low confidence").font(.caption).foregroundStyle(.orange) }
                        Text(String(format: "%.0f g", d.grams)).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                if !model.hasActiveNight {
                    Button("Start night") { showStart = true }.accessibilityIdentifier("startNightButton")
                }
                Button("Log a drink") { showLog = true }.accessibilityIdentifier("logButton")
                Button("Log from a photo") { showPhoto = true }.accessibilityIdentifier("photoLogButton")
            }
            Section("Party") {
                NavigationLink("Party circle") { PartyView(circle: model.circle).environmentObject(model) }
                    .accessibilityIdentifier("partyLink")
            }
            Section("Tonight") {
                if model.hasActiveNight {
                    Button("End the night", role: .destructive) { confirmEnd = true }
                        .accessibilityIdentifier("endNightButton")
                }
                if model.canCheckIn {
                    Button("I'm home safe") { Task { await model.checkIn() } }
                        .accessibilityIdentifier("checkInButton")
                } else if model.checkedInAt != nil {
                    Label("Checked in: home safe", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        .accessibilityIdentifier("checkedInLabel")
                }
            }
        }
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
