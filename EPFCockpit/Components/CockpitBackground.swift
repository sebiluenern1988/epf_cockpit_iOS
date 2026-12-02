import SwiftUI

/// Hintergrund des Cockpit-Tabs: Apple-Karte mit Standort und Route, abgedunkelt.
struct CockpitBackground: View {
    @EnvironmentObject private var navigation: NavigationService

    var body: some View {
        ZStack {
            Theme.bg
            RouteMapView(service: navigation, interactive: false)
                .opacity(0.8)
            LinearGradient(
                colors: [Theme.bg.opacity(0.92), Theme.bg.opacity(0.42), Theme.bg.opacity(0.62), Theme.bg.opacity(0.95)],
                startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
