import SwiftUI
import UIKit

@main
struct EPFCockpitApp: App {
    @StateObject private var scooter = ScooterConnection()
    @StateObject private var navigation = NavigationService()

    init() {
        // Segment-Picker (Fahrmodus) im Instrumenten-Look
        let segmented = UISegmentedControl.appearance()
        segmented.backgroundColor = UIColor(Theme.surface2)
        segmented.selectedSegmentTintColor = UIColor(Theme.speed)
        segmented.setTitleTextAttributes([.foregroundColor: UIColor(Theme.onSpeed)], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: UIColor(Theme.muted)], for: .normal)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(scooter)
                .environmentObject(navigation)
                .preferredColorScheme(.dark)
                .tint(Theme.speed)
        }
    }
}
