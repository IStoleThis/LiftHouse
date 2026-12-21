import SwiftUI

@main
struct LiftHouseApp: App {
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Theme.accent)
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active: store.refreshOnForeground()
            case .background: store.saveNow()
            default: break
            }
        }
    }
}
