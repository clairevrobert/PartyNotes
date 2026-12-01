import SwiftUI
import FirebaseAuth

/// Email and password sign-in (Auth emulator in Debug), a username gate, then onboarding or home.
struct ContentView: View {
    @StateObject private var session = SessionModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            switch session.state {
            case .loading:
                ProgressView("Signing in…").tint(Theme.cyan)
            case .signedOut:
                AuthView()
            case .needsUsername:
                UsernameGateView()
            case .ready(let model):
                Root().environmentObject(model)
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active { Task { await model.refresh() } }
                    }
            }
        }
        .environmentObject(session)
        .task { await session.start() }
        .tint(Theme.pink)
        .preferredColorScheme(.dark)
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
