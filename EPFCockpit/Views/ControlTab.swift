import SwiftUI

struct ControlTab: View {
    @EnvironmentObject private var scooter: ScooterConnection

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                TabHeader(title: "Steuerung")

                if let parked = scooter.parked {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(parked ? "Geparkt" : "Fahrbereit")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(Theme.text)
                            Text(parked ? "Der Motor ist gesperrt." : "Der Scooter lässt sich fahren.")
                                .font(.footnote)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        Toggle("Geparkt", isOn: Binding(
                            get: { scooter.parked ?? false },
                            set: { scooter.setParked($0) }
                        ))
                        .labelsHidden()
                        .tint(Theme.regen)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel("Modus")
                        Picker("Modus", selection: Binding(
                            get: { scooter.driveMode },
                            set: { scooter.setDriveMode($0) }
                        )) {
                            ForEach(ScooterConnection.DriveMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text("Kick Start: Der Motor setzt nach einem Anstoß ein. Stand Stop: Der Motor läuft aus dem Stand an. Der Modus wird beim Entparken gesendet.")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                    .card()

                    if let voice = scooter.voiceOn {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionLabel("Komfort")
                            Toggle(isOn: Binding(
                                get: { voice },
                                set: { scooter.setVoice($0) }
                            )) {
                                Text("Blinkerton").foregroundStyle(Theme.text)
                            }
                            .tint(Theme.power)
                        }
                        .card()
                    }
                } else {
                    Text("Warte auf den ersten Status des Scooters …")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 40)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .screenBackground()
    }
}
