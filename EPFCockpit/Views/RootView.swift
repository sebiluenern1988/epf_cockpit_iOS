import SwiftUI

struct RootView: View {
    @EnvironmentObject private var scooter: ScooterConnection
    @State private var showLog = false
    @State private var showSettings = false

    var body: some View {
        Group {
            if scooter.isLive {
                MainTabView(showLog: $showLog, showSettings: $showSettings)
            } else {
                NavigationStack {
                    ScanView(showLog: $showLog, showSettings: $showSettings)
                }
            }
        }
        .screenBackground()
        .sheet(isPresented: $showLog) {
            DebugLogView().preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().preferredColorScheme(.dark)
        }
    }
}

/// Hauptnavigation, sobald eine Verbindung steht.
struct MainTabView: View {
    @Binding var showLog: Bool
    @Binding var showSettings: Bool
    @EnvironmentObject private var navigation: NavigationService
    @State private var tab: Tab = .cockpit

    private enum Tab: Hashable { case cockpit, navigation, data, control, system }

    var body: some View {
        TabView(selection: $tab) {
            CockpitTab()
                .tabItem { Label("Cockpit", systemImage: "speedometer") }
                .tag(Tab.cockpit)
            NavigationTab()
                .tabItem { Label("Navigation", systemImage: "location.north.line") }
                .tag(Tab.navigation)
            DataTab()
                .tabItem { Label("Daten", systemImage: "chart.xyaxis.line") }
                .tag(Tab.data)
            ControlTab()
                .tabItem { Label("Steuerung", systemImage: "slider.horizontal.3") }
                .tag(Tab.control)
            SystemTab(showLog: $showLog, showSettings: $showSettings)
                .tabItem { Label("System", systemImage: "antenna.radiowaves.left.and.right") }
                .tag(Tab.system)
        }
        .tint(Theme.speed)
        .toolbarBackground(Theme.surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarColorScheme(.dark, for: .tabBar)
        // Cockpit: Bildschirm während der Fahrt nicht abdunkeln
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            navigation.start()
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}
