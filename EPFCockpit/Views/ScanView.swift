import SwiftUI
import CoreBluetooth

struct ScanView: View {
    @EnvironmentObject private var scooter: ScooterConnection

    var body: some View {
        List {
            Section {
                statusRow
                if let error = scooter.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.footnote)
                }
            }

            if scooter.phase == .reconnecting {
                Section {
                    Button("Wiederverbinden abbrechen", role: .cancel) {
                        scooter.disconnect()
                    }
                }
            } else {
                Section("Geräte in der Nähe") {
                    if scooter.devices.isEmpty {
                        Text(scooter.phase == .scanning ? "Suche läuft …" : "Keine Geräte gefunden")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(scooter.devices) { device in
                        Button {
                            scooter.connect(to: device.id)
                        } label: {
                            HStack {
                                Text(device.name)
                                Spacer()
                                Text("\(device.rssi) dBm")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(busy)
                    }
                }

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
            }

            if busy {
                Section {
                    Button("Abbrechen", role: .cancel) { scooter.disconnect() }
                }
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
                    .foregroundStyle(.green)
            }
        case .poweredOff:
            Label("Bluetooth ist ausgeschaltet", systemImage: "exclamationmark.circle")
                .foregroundStyle(.orange)
        case .unauthorized:
            Label("Bluetooth-Zugriff verweigert. Bitte in den iOS-Einstellungen erlauben.",
                  systemImage: "lock.circle")
                .foregroundStyle(.red)
        case .unsupported:
            Label("Bluetooth LE wird nicht unterstützt (Simulator?)", systemImage: "xmark.circle")
                .foregroundStyle(.red)
        default:
            Label("Bluetooth wird initialisiert …", systemImage: "hourglass")
                .foregroundStyle(.secondary)
        }
    }

    private func progress(_ text: String) -> some View {
        HStack {
            ProgressView()
            Text(text).padding(.leading, 8)
        }
    }
}
