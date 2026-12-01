import SwiftUI
import UIKit

struct DashboardView: View {
    @EnvironmentObject private var scooter: ScooterConnection

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let t = scooter.telemetry {
                    speedHeader(t)
                    metricsGrid(t)
                } else {
                    ProgressView("Warte auf Telemetrie …")
                        .padding(.vertical, 40)
                }
                controls
                footer
            }
            .padding()
        }
        // Cockpit: Bildschirm während der Fahrt nicht abdunkeln
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: Anzeige

    private func speedHeader(_ t: PulseTelemetry) -> some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(spacing: 0) {
                Text(String(format: "%.1f", t.speedKmh))
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                Text("km/h").foregroundStyle(.secondary)
            }
            Gauge(value: Double(t.batteryPercent), in: 0...100) {
                Text("Akku")
            } currentValueLabel: {
                Text("\(t.batteryPercent)%")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .scaleEffect(1.6)
            .frame(width: 80, height: 80)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func metricsGrid(_ t: PulseTelemetry) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            MetricTile(title: "Leistung", value: String(format: "%.0f", t.powerWatts), unit: "W")
            MetricTile(title: "Spannung", value: String(format: "%.1f", t.voltage), unit: "V")
            MetricTile(title: "Strom", value: String(format: "%.1f", t.currentA), unit: "A")
            MetricTile(title: "Fahrstufe", value: "\(t.gear)", unit: "")
            MetricTile(title: "Controller", value: "\(t.controllerTempC)", unit: "°C")
            MetricTile(title: "Motor", value: "\(t.motorTempC)", unit: "°C")
            MetricTile(title: "Tageskilometer", value: String(format: "%.1f", t.tripKm), unit: "km")
            MetricTile(title: "Gesamt", value: String(format: "%.1f", t.totalKm), unit: "km")
        }
    }

    // MARK: Steuerung

    private var controls: some View {
        GroupBox("Steuerung") {
            VStack(alignment: .leading, spacing: 14) {
                if scooter.parked == nil {
                    Text("Warte auf den ersten Status des Scooters …")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Toggle("Geparkt", isOn: Binding(
                        get: { scooter.parked ?? false },
                        set: { scooter.setParked($0) }
                    ))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Modus").font(.subheadline)
                        Picker("Modus", selection: Binding(
                            get: { scooter.driveMode },
                            set: { scooter.setDriveMode($0) }
                        )) {
                            ForEach(ScooterConnection.DriveMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text("Der Modus wird beim Entparken gesendet.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    if let voice = scooter.voiceOn {
                        Toggle("Blinkerton", isOn: Binding(
                            get: { voice },
                            set: { scooter.setVoice($0) }
                        ))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            if let model = scooter.deviceModel {
                Text("Modell: \(model)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let last = scooter.lastUpdate {
                    let age = max(0, Int(context.date.timeIntervalSince(last)))
                    Label(age <= 2 ? "Live" : "Letzte Daten vor \(age) s",
                          systemImage: age <= 2 ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(age <= 2 ? Color.green : Color.orange)
                }
            }
        }
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}
