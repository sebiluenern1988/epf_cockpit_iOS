import SwiftUI

/// Große Überschrift jedes Tabs mit Gerätename und Live-Status.
struct TabHeader: View {
    let title: String
    @EnvironmentObject private var scooter: ScooterConnection

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.text)
                if let name = scooter.deviceName {
                    Text(name)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer()
            LiveChip()
        }
        .padding(.top, 8)
    }
}

struct LiveChip: View {
    @EnvironmentObject private var scooter: ScooterConnection

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let age = scooter.lastUpdate.map { max(0, Int(context.date.timeIntervalSince($0))) }
            let live = (age ?? 99) <= 2
            Text(live ? "● Live" : (age.map { "Daten vor \($0) s" } ?? "Warte …"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(live ? Theme.regen : Theme.warn)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.surface, in: Capsule())
                .overlay(Capsule().stroke(Theme.line))
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var unit: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .card(padding: 12)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(0.6)
            .foregroundStyle(Theme.muted)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var valueColor: Color = Theme.muted

    var body: some View {
        HStack {
            Text(label).foregroundStyle(Theme.text)
            Spacer()
            Text(value).foregroundStyle(valueColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

struct NavRow: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Theme.text)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct CardDivider: View {
    var body: some View {
        Divider().overlay(Theme.line)
    }
}
