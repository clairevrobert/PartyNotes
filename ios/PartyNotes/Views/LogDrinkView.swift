import SwiftUI

/// Manual drink entry (Phase 2). Photo analysis arrives in Phase 3.
struct LogDrinkView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var sizeText = ""
    @State private var abvText = ""
    @State private var hoursAgo = 0.0
    @State private var askStartNight = false
    @State private var pending: (standard: Bool, size: Double?, abv: Double?)?

    private var size: Double? { Double(sizeText).flatMap { $0 > 0 ? $0 : nil } }
    private var abv: Double? { Double(abvText).flatMap { $0 >= 0 && $0 <= 95 ? $0 : nil } }   // 0 = no alcohol, e.g. water

    var body: some View {
        NavigationStack {
            Form {
                Section("Drink") {
                    TextField("Name (optional)", text: $name).nightRow()
                    TextField("Size (mL)", text: $sizeText).keyboardType(.decimalPad)
                        .accessibilityIdentifier("sizeField")
                        .nightRow()
                    TextField("ABV (%)", text: $abvText).keyboardType(.decimalPad)
                        .accessibilityIdentifier("abvField")
                        .nightRow()
                }
                Section("When") {
                    Picker("Time", selection: $hoursAgo) {
                        Text("Now").tag(0.0)
                        Text("1 hour ago").tag(1.0)
                        Text("2 hours ago").tag(2.0)
                        Text("3 hours ago").tag(3.0)
                    }
                    .nightRow()
                }
                if let message = model.errorMessage {
                    Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow()
                }
                Section {
                    Button("Log this drink") { submit(standard: false) }
                        .disabled(size == nil || abv == nil)
                        .buttonStyle(NeonButtonStyle())
                        .accessibilityIdentifier("logDrinkButton")
                    Button("Log one standard drink (14 g)") { submit(standard: true) }
                        .buttonStyle(GhostButtonStyle(color: Theme.cyan))
                        .accessibilityIdentifier("logStandardButton")
                }
                .plainRow()
            }
            .nightScreen()
            .navigationTitle("Log a drink")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .confirmationDialog("Start tonight?", isPresented: $askStartNight, titleVisibility: .visible) {
                Button("Start tonight") { Task { await start() } }
                Button("Cancel", role: .cancel) { pending = nil }
            } message: {
                Text("There is no active night. Your night will start at this drink's time.")
            }
        }
    }

    private func submit(standard: Bool) {
        pending = (standard, size, abv)
        if model.hasActiveNight { Task { await commit() } } else { askStartNight = true }
    }

    private func start() async {
        await model.startNight(hoursAgo: hoursAgo)   // start = the drink's time
        await commit()
    }

    private func commit() async {
        guard let p = pending else { return }
        let ok = await model.logDrink(
            name: name.isEmpty ? (p.standard ? "Standard drink" : "Drink") : name,
            drinkType: "other", sizeMl: p.size, abvPercent: p.abv,
            standardDrink: p.standard, hoursAgo: hoursAgo)
        if ok { dismiss() }
    }
}
