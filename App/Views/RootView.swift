import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        Group {
            if store.state.onboarded {
                MainTabView()
            } else {
                OnboardingView()
            }
        }
        .animation(.default, value: store.state.onboarded)
    }
}

struct MainTabView: View {
    @EnvironmentObject private var store: AppStore
    @State private var tab = LaunchOptions.initialTab

    var body: some View {
        TabView(selection: $tab) {
            TodayView(selectTab: { tab = $0 })
                .tabItem { Label("Today", systemImage: "sun.max.fill") }
                .tag(0)
            ProgramView()
                .tabItem { Label("Program", systemImage: "figure.strengthtraining.traditional") }
                .tag(1)
            MealsView()
                .tabItem { Label("Meals", systemImage: "fork.knife") }
                .tag(2)
            GroceriesView()
                .tabItem { Label("Groceries", systemImage: "cart.fill") }
                .badge(store.state.shoppingChecked.isEmpty ? 0 : store.remainingGroceryCount)
                .tag(3)
            ProfileView()
                .tabItem { Label("Me", systemImage: "person.crop.circle.fill") }
                .tag(4)
        }
    }
}
