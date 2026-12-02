import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var scooter: ScooterConnection
    @EnvironmentObject private var navigation: NavigationService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("PIN (6 Ziffern)")
                        Spacer()
                        TextField("PIN", text: $scooter.pin)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 110)
                            .onChange(of: scooter.pin) { value in
                                let cleaned = String(value.filter(\.isNumber).prefix(6))
                                if cleaned != value { scooter.pin = cleaned }
                            }
                    }
                } header: {
                    Text("PIN")
                } footer: {
                    Text("Werkseinstellung laut Protokolldoku: \(ScooterCommand.defaultPIN). Bei falscher PIN trennt der Scooter die Verbindung.")
                }
                .listRowBackground(Theme.surface)

                Section("Verbindung") {
                    Toggle("Automatisch wiederverbinden", isOn: $scooter.autoReconnect)
                    Toggle("Alle Bluetooth-Geräte anzeigen", isOn: $scooter.showAllDevices)
                }
                .listRowBackground(Theme.surface)

                Section {
                    Stepper(value: $scooter.fullRangeKm, in: 5...100, step: 1) {
                        Text("Reichweite voll: \(Int(scooter.fullRangeKm)) km")
                    }
                } header: {
                    Text("Reichweite")
                } footer: {
                    Text("Startwert der Schätzung. Nach ca. 0,5 km Fahrt und 2 % Akkuverbrauch rechnet die App mit deinem gemessenen Verbrauch.")
                }
                .listRowBackground(Theme.surface)

                Section {
                    Toggle("Sprachansagen", isOn: $navigation.voiceEnabled)
                } header: {
                    Text("Navigation")
                } footer: {
                    Text("Abbiegehinweise werden auf Deutsch angesagt.")
                }
                .listRowBackground(Theme.surface)

                Section {
                    Toggle("Rohdaten im Log mitschreiben", isOn: $scooter.logRawFrames)
                } header: {
                    Text("Fehlersuche")
                } footer: {
                    Text("Schreibt jedes empfangene Paket ins Debug-Log (ca. 8 pro Sekunde).")
                }
                .listRowBackground(Theme.surface)
            }
            .tint(Theme.regen)
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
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
