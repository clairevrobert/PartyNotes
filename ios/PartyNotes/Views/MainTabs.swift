import SwiftUI

/// The three bottom tabs (Wave 2). Selection lives here and Home gets a binding, so tapping
/// "PartyCircle" on Home switches to People. Each tab has its own NavigationStack; sign-out replaces
/// this whole view from ContentView, so no pushed page survives it.
enum AppTab: Hashable { case home, people, profile }

struct MainTabs: View {
    @EnvironmentObject var model: AppModel
    @State private var selection: AppTab = .home

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { HomeView(selectedTab: $selection) }
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)
            NavigationStack { PartyView(circle: model.circle) }
                .tabItem { Label("People", systemImage: "person.2") }
                .tag(AppTab.people)
            NavigationStack { ProfileView() }
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(AppTab.profile)
        }
        .tint(Theme.pink)
    }
}
