import SwiftUI
import FirebaseAuth

/// Email and password sign-in (Auth emulator in Debug), a username gate, then onboarding or home.
/// Each state has its own NavigationStack (the signed-in state has one per tab, see MainTabs), so signing
/// out from a pushed page (Settings) discards it and lands on the sign-in screen.
struct ContentView: View {
    @StateObject private var session = SessionModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                NavigationStack { ProgressView("Signing in…").tint(Theme.cyan) }
            case .signedOut:
                NavigationStack { AuthView() }
            case .needsUsername:
                NavigationStack { UsernameGateView() }
            case .ready(let model):
                // The tabs each hold their own NavigationStack (MainTabs), so this state's whole view tree,
                // pushed pages included, is discarded when signing out switches the state.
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
        case .onboarding: NavigationStack { OnboardingView() }
        case .home: MainTabs()
        }
    }
}

#Preview { ContentView() }
