import SwiftUI

struct CockpitTab: View {
    @EnvironmentObject private var scooter: ScooterConnection

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                TabHeader(title: "Cockpit")

                if let t = scooter.telemetry {
                    CockpitGauge(speedKmh: t.speedKmh,
                                 powerWatts: t.powerWatts,
                                 batteryPercent: t.batteryPercent)
                        .frame(maxWidth: 340)
                        .padding(.top, 6)

                    GaugeLegend()

                    rangeCard

                    HStack(spacing: 8) {
                        StatTile(title: "Tageskm", value: String(format: "%.1f", t.tripKm), unit: "km")
                        StatTile(title: "Spannung", value: String(format: "%.1f", t.voltage), unit: "V")
                        StatTile(title: "Controller", value: "\(t.controllerTempC)", unit: "°C")
                    }

                    switches

                    Text("Fahrstufe \(t.gear)")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                } else {
                    ProgressView("Warte auf Telemetrie …")
                        .tint(Theme.speed)
                        .foregroundStyle(Theme.muted)
                        .padding(.vertical, 80)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(ScooterBackdrop())
    }

    private var rangeCard: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Restreichweite")
                    .font(.caption).foregroundStyle(Theme.muted)
                Text(scooter.rangeEstimate?.measured == true
                     ? "aus deinem Verbrauch geschätzt"
                     : "nach Akkustand geschätzt")
                    .font(.caption2).foregroundStyle(Theme.muted)
            }
            Spacer()
            Text("≈ \(Int((scooter.rangeEstimate?.km ?? 0).rounded()))")
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            Text("km").font(.callout).foregroundStyle(Theme.muted)
        }
        .card()
    }

    @ViewBuilder
    private var switches: some View {
        if scooter.parked != nil {
            VStack(spacing: 0) {
                switchRow("Parkbremse", on: Binding(
                    get: { scooter.parked ?? false },
                    set: { scooter.setParked($0) }), tint: Theme.regen)
                CardDivider()
                // Im Pulse-Plus-Protokoll ist kein Licht-Befehl dokumentiert.
                switchRow("Licht", on: .constant(false), tint: Theme.power, note: "nicht verfügbar")
                    .disabled(true)
                CardDivider()
                switchRow("Zero-Start", on: Binding(
                    get: { scooter.driveMode == .standStop },
                    set: { scooter.setDriveMode($0 ? .standStop : .kickStart) }), tint: Theme.speed)
            }
            .card(padding: 0)
        }
    }

    private func switchRow(_ title: String, on: Binding<Bool>, tint: Color, note: String? = nil) -> some View {
        Toggle(isOn: on) {
            HStack {
                Text(title).foregroundStyle(Theme.text)
                if let note { Text(note).font(.caption).foregroundStyle(Theme.muted) }
            }
        }
        .tint(tint)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
