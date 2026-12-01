import SwiftUI
import PhotosUI
import AnalysisKit

/// Photo-to-drink logging (Phase 3). Live mode picks a library photo and calls the function;
/// replay mode (`-replayDir <path>`) picks a saved test photo and reads its saved response.
struct PhotoLogView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: PhotoLogModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var hoursAgo = 0.0
    @State private var askStartNight = false
    var onManualEntry: () -> Void = {}

    private let replay: ReplayAnalyzer?

    init(mode: AnalyzerMode, onManualEntry: @escaping () -> Void = {}) {
        switch mode {
        case .live:
            replay = nil
            _model = StateObject(wrappedValue: PhotoLogModel(analyzer: LiveAnalyzer()))
        case .replay(let dir):
            let r = ReplayAnalyzer(directory: dir)
            replay = r
            _model = StateObject(wrappedValue: PhotoLogModel(analyzer: r))
        }
        self.onManualEntry = onManualEntry
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.stage {
                case .picking: pickerView
                case .analyzing: ProgressView("Reading the photo…").tint(Theme.cyan).accessibilityIdentifier("analyzing")
                case .failed(let message): failedView(message)
                case .review: reviewView
                }
            }
            .background(NightBackground())
            .tint(Theme.pink)
            .preferredColorScheme(.dark)
            .navigationTitle("Log from a photo")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }   // logs nothing
            .confirmationDialog("Start tonight?", isPresented: $askStartNight, titleVisibility: .visible) {
                Button("Start tonight") { Task { await app.startNight(hoursAgo: hoursAgo); await commit() } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("There is no active night. Your night will start at this drink's time.") }
        }
    }

    // MARK: picking

    @ViewBuilder private var pickerView: some View {
        if let replay {
            List(replay.photoIds(), id: \.self) { id in
                Button(id) { Task { await analyzeSaved(id, replay) } }
                    .accessibilityIdentifier("replayPhoto_\(id)")
                    .nightRow()
            }
            .nightScreen()
        } else {
            VStack(spacing: 16) {
                PhotosPicker(selection: $pickerItem, matching: .images) { Label("Choose a photo", systemImage: "photo") }
                    .buttonStyle(NeonButtonStyle()).padding(.horizontal, 24)
                    .accessibilityIdentifier("choosePhoto")
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: { Label("Take a photo", systemImage: "camera") }
                        .buttonStyle(GhostButtonStyle(color: Theme.cyan)).padding(.horizontal, 24)
                        .accessibilityIdentifier("takePhoto")
                }
                Text("The photo is shrunk and stripped of location data on this phone before it is sent.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    showCamera = false
                    guard let raw = image?.jpegData(compressionQuality: 0.9) else { return }
                    Task { await analyzeLive(data: raw) }
                }.ignoresSafeArea()
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task { await analyzeLive(item) }
            }
        }
    }

    private func analyzeLive(_ item: PhotosPickerItem) async {
        await analyzeLive(data: try? await item.loadTransferable(type: Data.self))
    }

    /// Library and camera photos both go through ImagePrep (1024 px, orientation fixed, no EXIF/GPS).
    private func analyzeLive(data raw: Data?) async {
        guard let raw, let jpeg = try? ImagePrep.prepare(raw) else {
            await model.analyze(AnalysisRequest(jpeg: Data()))   // fails through the same retry/manual path
            return
        }
        await model.analyze(AnalysisRequest(jpeg: jpeg))
    }

    private func analyzeSaved(_ id: String, _ replay: ReplayAnalyzer) async {
        let raw = replay.photoURL(for: id).flatMap { try? Data(contentsOf: $0) } ?? Data()
        let jpeg = (try? ImagePrep.prepare(raw)) ?? raw      // same prep as live; replay ignores the bytes
        await model.analyze(AnalysisRequest(jpeg: jpeg, photoId: id))
    }

    // MARK: failure (contract rule 6: never log silently)

    private func failedView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Text(message).multilineTextAlignment(.center).padding(.horizontal)
            Button("Try again") { Task { await model.retry() } }.buttonStyle(NeonButtonStyle()).padding(.horizontal, 24).accessibilityIdentifier("retryButton")
            Button("Enter it manually") { dismiss(); onManualEntry() }.buttonStyle(GhostButtonStyle(color: Theme.pink)).padding(.horizontal, 24).accessibilityIdentifier("manualButton")
            Button("Choose another photo") { model.startOver() }.buttonStyle(GhostButtonStyle(color: Theme.cyan)).padding(.horizontal, 24)
        }
    }

    // MARK: review

    private var reviewView: some View {
        Form {
            if let badge = model.badgeText {
                Section { Text(badge).foregroundStyle(Theme.amber).accessibilityIdentifier("badge").nightRow() }
            }
            questionSection
            Section("Drink (you can correct it)") {
                TextField("Name", text: edited($model.nameText))
                TextField("Volume drunk (mL)", text: edited($model.sizeText)).keyboardType(.decimalPad)
                    .accessibilityIdentifier("reviewSize")
                TextField("ABV (%)", text: edited($model.abvText)).keyboardType(.decimalPad)
                    .accessibilityIdentifier("reviewAbv")
                if let g = model.finalDraft?.grams {
                    Text(String(format: "%.1f g of alcohol", g)).foregroundStyle(Theme.cyan).accessibilityIdentifier("reviewGrams")
                    if let t = model.standardDrinksText { Text(t).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            Section("When") {
                Picker("Time", selection: $hoursAgo) {
                    Text("Now").tag(0.0); Text("1 hour ago").tag(1.0)
                    Text("2 hours ago").tag(2.0); Text("3 hours ago").tag(3.0)
                }
                .nightRow()
            }
            if let message = app.errorMessage { Text(message).foregroundStyle(Theme.danger).font(.footnote).plainRow() }
            Section {
                Button("Log this drink") { submit() }
                    .disabled(model.finalDraft == nil)
                    .buttonStyle(NeonButtonStyle())
                    .plainRow()
                    .accessibilityIdentifier("logPhotoDrink")
                if model.draft == nil { Text("Answer the question above to continue.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .nightScreen()
    }

    /// Editing a field marks the drink as user-corrected.
    private func edited(_ b: Binding<String>) -> Binding<String> {
        Binding(get: { b.wrappedValue }, set: { b.wrappedValue = $0; model.userChangedField() })
    }

    @ViewBuilder private var questionSection: some View {
        switch model.question {
        case .packCount:
            Section("How many did you drink?") {
                Stepper("\(model.packCount) of this pack", value: $model.packCount, in: 1...100)
                    .accessibilityIdentifier("packStepper")
                Button(model.packConfirmed ? "Count confirmed" : "Confirm \(model.packCount)") { model.packConfirmed = true }
                    .accessibilityIdentifier("confirmPack")
                customAmount
            }
        case .shotsOrGlasses(let kind):
            Section(kind == .shot ? "How many shots?" : "How many glasses?") {
                Stepper(String(format: "%g", model.servings), value: $model.servings, in: 0.5...40, step: 0.5)
                    .accessibilityIdentifier("servingsStepper")
                Button(model.servingsConfirmed ? "Confirmed" : "Confirm") { model.servingsConfirmed = true }
                    .accessibilityIdentifier("confirmServings")
                customAmount
            }
        case .wholeContainer:
            Section("Amount") {
                Picker("Amount", selection: $model.lowerChoice) {
                    Text("Whole container").tag(PhotoLogModel.LowerChoice.whole)
                    Text("Half").tag(PhotoLogModel.LowerChoice.half)
                    Text("Custom").tag(PhotoLogModel.LowerChoice.custom)
                }.pickerStyle(.segmented)
                if model.lowerChoice == .custom { customField }
            }
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder private var customAmount: some View {
        Toggle("Custom amount instead", isOn: $model.useCustomAmount)
        if model.useCustomAmount { customField }
    }

    private var customField: some View {
        HStack {
            TextField("Amount", text: $model.customAmountText).keyboardType(.decimalPad)
            Picker("Unit", selection: $model.customUnit) {
                ForEach(PhotoLogModel.Unit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).frame(maxWidth: 130)
        }
    }

    // MARK: log

    private func submit() {
        guard model.finalDraft != nil else { return }
        // No active night: ask to start one, even for a no-alcohol drink like water.
        if app.hasActiveNight { Task { await commit() } } else { askStartNight = true }
    }

    private func commit() async {
        guard let d = model.finalDraft else { return }       // nothing logged until answered
        if await app.logDraft(d, hoursAgo: hoursAgo) { dismiss() }
    }
}

/// Minimal camera sheet. The system asks for camera permission using the Info.plist text.
struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void
        init(_ f: @escaping (UIImage?) -> Void) { onFinish = f }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}
