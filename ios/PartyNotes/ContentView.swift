import SwiftUI
import FirebaseAuth

/// Signs in (Auth emulator in Debug), then shows onboarding or the home screen.
struct ContentView: View {
    @State private var model: AppModel?
    @State private var signInError: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            if let model {
                Root().environmentObject(model)
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active { Task { await model.refresh() } }
                    }
            } else if let signInError {
                Text(signInError).font(.footnote).padding()
            } else {
                ProgressView("Signing in…").tint(Theme.cyan)
            }
        }
        .task { await signIn() }
        .tint(Theme.pink)
        .preferredColorScheme(.dark)
    }

    private func signIn() async {
        guard model == nil else { return }
        #if DEBUG
        // UI tests pass this flag so each run starts as a brand-new emulator user.
        if ProcessInfo.processInfo.arguments.contains("-uiTestFreshUser") {
            try? Auth.auth().signOut()
        }
        #endif
        do {
            let user = try await Auth.auth().signInAnonymously().user
            let m = AppModel(store: FirestorePartyStore(uid: user.uid), uid: user.uid)
            model = m
            await m.load()
        } catch {
            signInError = "Sign-in failed: \(error.localizedDescription)"
        }
    }
}

private struct Root: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        switch model.phase {
        case .loading: ProgressView()
        case .onboarding: OnboardingView()
        case .home: HomeView()
        }
    }
}

#Preview { ContentView() }
