import SwiftUI

@main
struct BulletJournalApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .environment(\.locale, model.language.locale)
                .tint(Theme.accent)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { model.becameActive() } else { model.becameInactive() }
                }
        }
    }
}

struct RootView: View {
    let model: AppModel
    @State private var showSettings = false

    var body: some View {
        if model.isConnected {
            NavigationStack {
                TodayScreen(model: model) { showSettings = true }
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(isPresented: $showSettings) { SettingsScreen(model: model) }
            }
        } else {
            ConnectScreen(model: model)
                .onAppear { showSettings = false }
        }
    }
}
