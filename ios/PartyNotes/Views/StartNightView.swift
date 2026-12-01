import SwiftUI
import NightKit

/// Start Night sheet (CONTRACTS section 3): "I started earlier" up to 6 hours, and which
/// circle to share with. The circle is preselected when it is eligible; sharing never
/// happens without this choice.
struct StartNightView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var circle: CircleModel
    @Environment(\.dismiss) private var dismiss
    @State private var hoursAgo = 0.0
    @State private var share = true

    private var startedAt: Date { Date().addingTimeInterval(-hoursAgo * 3600) }
    private var eligible: Bool { circle.canShare(nightStartedAt: startedAt) }

    var body: some View {
        NavigationStack {
            Form {
                Section("When did the night start?") {
                    Picker("Start", selection: $hoursAgo) {
                        Text("Now").tag(0.0)
                        ForEach([1, 2, 3, 4, 5, 6], id: \.self) { h in Text("I started \(h) h earlier").tag(Double(h)) }
                    }
                    .accessibilityIdentifier("startPicker")
                        .nightRow()
                }
                if eligible, let info = circle.info {
                    Section("Share with") {
                        Toggle("Party \(info.id)", isOn: $share).accessibilityIdentifier("shareToggle").nightRow()
                    }
                } else if circle.state == .active {
                    Section { Text("This party can't take a night that started at that time.").font(.footnote).nightRow() }
                }
                if let message = model.errorMessage { Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow() }
                Section {
                    Button("Start night") {
                        Task {
                            let targets = (eligible && share) ? circle.info.map { [$0] } ?? [] : []
                            await model.startNight(hoursAgo: hoursAgo, share: targets)
                            if model.hasActiveNight { dismiss() }
                        }
                    }
                    .buttonStyle(NeonButtonStyle())
                    .accessibilityIdentifier("confirmStartNight")
                }
                .plainRow()
            }
            .nightScreen()
            .navigationTitle("Start night")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
