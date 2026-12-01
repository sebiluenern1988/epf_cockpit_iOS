import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var scooter: ScooterConnection
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("PIN (6 Ziffern)", text: $scooter.pin)
                        .keyboardType(.numberPad)
                        .onChange(of: scooter.pin) { value in
                            let cleaned = String(value.filter(\.isNumber).prefix(6))
                            if cleaned != value { scooter.pin = cleaned }
                        }
                } header: {
                    Text("PIN")
                } footer: {
                    Text("Werkseinstellung laut Protokolldoku: \(ScooterCommand.defaultPIN). Bei falscher PIN trennt der Scooter die Verbindung.")
                }

                Section("Verbindung") {
                    Toggle("Automatisch wiederverbinden", isOn: $scooter.autoReconnect)
                    Toggle("Alle Bluetooth-Geräte anzeigen", isOn: $scooter.showAllDevices)
                }

                Section {
                    Toggle("Rohdaten im Log mitschreiben", isOn: $scooter.logRawFrames)
                } header: {
                    Text("Fehlersuche")
                } footer: {
                    Text("Schreibt jedes empfangene Paket ins Debug-Log (ca. 8 pro Sekunde).")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }
}
