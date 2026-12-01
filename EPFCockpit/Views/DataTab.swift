import SwiftUI

struct DataTab: View {
    @EnvironmentObject private var scooter: ScooterConnection

    private var peak: Int {
        Int((scooter.powerHistory.max() ?? 0).rounded(.up).clamped(toAtLeast: 0))
    }

    private var regen: String {
        guard let minimum = scooter.powerHistory.min(), minimum < -4 else { return "–" }
        return "\(Int((-minimum).rounded())) W"
    }

    private var average: Int {
        guard !scooter.powerHistory.isEmpty else { return 0 }
        return Int((scooter.powerHistory.reduce(0, +) / Double(scooter.powerHistory.count)).rounded())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                TabHeader(title: "Daten")

                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel("Leistung der letzten 60 s")
                    PowerChart(samples: scooter.powerHistory)
                        .frame(height: 140)
                    HStack {
                        summary("Spitze", "\(peak) W")
                        summary("Rekuperation", regen)
                        summary("Mittel", "\(average) W")
                    }
                }
                .card()

                if let t = scooter.telemetry {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                        StatTile(title: "Spannung", value: String(format: "%.1f", t.voltage), unit: "V")
                        StatTile(title: "Strom", value: String(format: "%.1f", t.currentA), unit: "A")
                        StatTile(title: "Controller", value: "\(t.controllerTempC)", unit: "°C")
                        StatTile(title: "Motor", value: "\(t.motorTempC)", unit: "°C")
                        StatTile(title: "Tageskilometer", value: String(format: "%.1f", t.tripKm), unit: "km")
                        StatTile(title: "Gesamt", value: String(format: "%.1f", t.totalKm), unit: "km")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .screenBackground()
    }

    private func summary(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption).foregroundStyle(Theme.muted)
            Text(value)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension Double {
    func clamped(toAtLeast minimum: Double) -> Double { Swift.max(self, minimum) }
}
