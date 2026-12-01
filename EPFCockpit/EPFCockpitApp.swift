import SwiftUI

@main
struct EPFCockpitApp: App {
    @StateObject private var scooter = ScooterConnection()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(scooter)
        }
    }
}
