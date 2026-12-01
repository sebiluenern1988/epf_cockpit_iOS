import SwiftUI

struct SystemTab: View {
    @EnvironmentObject private var scooter: ScooterConnection
    @Binding var showLog: Bool
    @Binding var showSettings: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                TabHeader(title: "System")

                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel("Verbindung")
                    VStack(spacing: 0) {
                        InfoRow(label: "Gerät", value: scooter.deviceName ?? "–")
                        CardDivider()
                        InfoRow(label: "Modell", value: scooter.deviceModel ?? "wird abgefragt …")
                        CardDivider()
                        InfoRow(label: "Status", value: "verbunden", valueColor: Theme.regen)
                    }
                    .card(padding: 0)
                }

                VStack(spacing: 0) {
                    NavRow(title: "Einstellungen") { showSettings = true }
                    CardDivider()
                    NavRow(title: "Debug-Log") { showLog = true }
                }
                .card(padding: 0)

                Button(role: .destructive) {
                    scooter.disconnect()
                } label: {
                    Text("Verbindung trennen")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.bad)
                .card(padding: 0)

                Text("Version 0.2 · Protokoll nach der Dokumentation des EPF Pulse Plus. Ob der EPF-2 Pro identisch funkt, ist ungeprüft.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .screenBackground()
    }
}
