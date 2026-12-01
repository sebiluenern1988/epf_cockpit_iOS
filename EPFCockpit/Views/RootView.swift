import SwiftUI

struct RootView: View {
    @EnvironmentObject private var scooter: ScooterConnection
    @State private var showLog = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if scooter.isLive {
                    DashboardView()
                } else {
                    ScanView()
                }
            }
            .navigationTitle(scooter.deviceName ?? "EPF Cockpit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if scooter.isLive {
                        Button("Trennen") { scooter.disconnect() }
                    } else {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Einstellungen")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showLog = true
                    } label: {
                        Image(systemName: "terminal")
                    }
                    .accessibilityLabel("Debug-Log")
                }
            }
            .sheet(isPresented: $showLog) { DebugLogView() }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }
}
