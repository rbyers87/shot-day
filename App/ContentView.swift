import SwiftUI

enum AppTab: Hashable {
    case today, history, customize
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let key = "appearance"

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct ContentView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Appearance.key) private var appearance: Appearance = .system
    @State private var tab: AppTab = .today

    var body: some View {
        TabView(selection: $tab) {
            TodayView()
                .tabItem { Label("Today", systemImage: "syringe.fill") }
                .tag(AppTab.today)
            HistoryView(showToday: { tab = .today })
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                .tag(AppTab.history)
            CustomizeView()
                .tabItem { Label("Customize", systemImage: "slider.horizontal.3") }
                .tag(AppTab.customize)
        }
        .tint(Theme.accent)
        .fontDesign(.rounded)
        .preferredColorScheme(appearance.colorScheme)
        .sensoryFeedback(.success, trigger: store.logs.count)
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { store.refresh() }
        }
    }
}
