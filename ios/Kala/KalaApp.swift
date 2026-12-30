import SwiftUI

@main struct KalaApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group { if model.onboarded { MainTabs() } else { WelcomeView() } }
                .environment(model)
                .tint(K.accent)
                .preferredColorScheme(model.theme == "dark" ? .dark : model.theme == "light" ? .light : nil)
                .task { await model.watchAccount() }
                .onChange(of: phase, initial: true) { if phase == .active { Task { await model.becameActive() } } }
                .onChange(of: model.onboarded) { Task { await model.becameActive() } }
                .alert(model.message ?? "", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) { Button("OK") {} }
        }
    }
}

struct MainTabs: View {
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { TodayView(openPuasa: { tab = 2 }) }.tabItem { Label("Hari Ini", systemImage: "sun.max") }.tag(0)
            NavigationStack { TrackerView() }.tabItem { Label("Sholat", systemImage: "checkmark.circle") }.tag(1)
            NavigationStack { PuasaView() }.tabItem { Label("Puasa", systemImage: "moon.stars") }.tag(2)
            NavigationStack { QuranView() }.tabItem { Label("Quran", systemImage: "book") }.tag(3)
            NavigationStack { MoreView() }.tabItem { Label("Lainnya", systemImage: "square.grid.2x2") }.tag(4)
        }
    }
}
