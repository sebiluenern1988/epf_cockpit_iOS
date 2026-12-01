import SwiftUI
import CoreBluetooth

struct ScanView: View {
    @EnvironmentObject private var scooter: ScooterConnection
    @Binding var showLog: Bool
    @Binding var showSettings: Bool

    var body: some View {
        List {
            Section {
                statusRow
                if let error = scooter.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.bad)
                        .font(.footnote)
                }
            }
            .listRowBackground(Theme.surface)

            if scooter.phase == .reconnecting {
                Section {
                    Button("Wiederverbinden abbrechen") { scooter.disconnect() }
                }
                .listRowBackground(Theme.surface)
            } else {
                Section {
                    if scooter.devices.isEmpty {
                        Text(scooter.phase == .scanning ? "Suche läuft …" : "Keine Geräte gefunden")
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(scooter.devices) { device in
                        Button {
                            scooter.connect(to: device.id)
                        } label: {
                            HStack {
                                Text(device.name).foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(device.rssi) dBm")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        .disabled(busy)
                    }
                } header: {
                    Text("Geräte in der Nähe")
                }
                .listRowBackground(Theme.surface)

                Section {
                    Button(scooter.phase == .scanning ? "Suche stoppen" : "Suche starten") {
                        scooter.phase == .scanning ? scooter.stopScan() : scooter.startScan()
                    }
                    .disabled(busy)
                } footer: {
                    Text(scooter.showAllDevices
                         ? "Alle Bluetooth-Geräte werden angezeigt."
                         : "Angezeigt werden Geräte, deren Name mit HW_, ePF, EPF oder ZYD beginnt.")
                }
                .listRowBackground(Theme.surface)
            }

            if busy {
                Section {
                    Button("Abbrechen") { scooter.disconnect() }
                }
                .listRowBackground(Theme.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Scooter suchen")
        .navigationBarTitleDisplayMode(.large)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Einstellungen")
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showLog = true } label: { Image(systemName: "terminal") }
                    .accessibilityLabel("Debug-Log")
            }
        }
        .onAppear { scooter.startScan() }
        .onDisappear { scooter.stopScan() }
    }

    private var busy: Bool {
        scooter.phase == .connecting || scooter.phase == .authenticating
    }

    @ViewBuilder
    private var statusRow: some View {
        switch scooter.bluetoothState {
        case .poweredOn:
            switch scooter.phase {
            case .connecting:
                progress("Verbinde …")
            case .authenticating:
                progress("Prüfe PIN …")
            case .reconnecting:
                progress("Verbindung verloren, verbinde erneut …")
            default:
                Label("Bluetooth bereit", systemImage: "checkmark.circle")
                    .foregroundStyle(Theme.regen)
            }
        case .poweredOff:
            Label("Bluetooth ist ausgeschaltet", systemImage: "exclamationmark.circle")
                .foregroundStyle(Theme.warn)
        case .unauthorized:
            Label("Bluetooth-Zugriff verweigert. Bitte in den iOS-Einstellungen erlauben.",
                  systemImage: "lock.circle")
                .foregroundStyle(Theme.bad)
        case .unsupported:
            Label("Bluetooth LE wird nicht unterstützt (Simulator?)", systemImage: "xmark.circle")
                .foregroundStyle(Theme.bad)
        default:
            Label("Bluetooth wird initialisiert …", systemImage: "hourglass")
                .foregroundStyle(Theme.muted)
        }
    }

    private func progress(_ text: String) -> some View {
        HStack {
            ProgressView().tint(Theme.speed)
            Text(text).foregroundStyle(Theme.text).padding(.leading, 8)
        }
    }
}
