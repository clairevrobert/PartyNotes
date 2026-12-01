import SwiftUI
import BACKit
import NightKit

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var weightText = ""
    @State private var sex: Sex = .male
    @State private var saving = false

    private var weightValid: Bool { ProfileInput.parseWeightLbs(weightText) != nil }

    var body: some View {
        Form {
            Section {
                TextField("Weight (lb)", text: $weightText)
                    .keyboardType(.decimalPad)
                    .accessibilityIdentifier("weightField")
                    .nightRow()
                Picker("Sex", selection: $sex) {
                    Text("Male").tag(Sex.male)
                    Text("Female").tag(Sex.female)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("sexPicker")
                .nightRow()
            } header: {
                Text("About you")
            } footer: {
                Text("Used only to estimate your level. Saved privately to your account; never shown to anyone else. Any positive weight works.")
            }
            if let message = model.errorMessage {
                Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow()
            }
            Button("Continue") {
                saving = true
                Task { await model.completeOnboarding(weightText: weightText, sex: sex); saving = false }
            }
            .disabled(!weightValid || saving)
            .buttonStyle(NeonButtonStyle())
            .plainRow()
            .accessibilityIdentifier("continueButton")
        }
        .nightScreen()
        .navigationTitle("Welcome")
    }
}
