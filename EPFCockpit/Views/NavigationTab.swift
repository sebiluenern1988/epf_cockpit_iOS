import SwiftUI

struct NavigationTab: View {
    @EnvironmentObject private var scooter: ScooterConnection
    @EnvironmentObject private var navigation: NavigationService

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                TabHeader(title: "Navigation")

                if navigation.isNavigating {
                    guidanceView
                } else if navigation.destination != nil, navigation.state == .ready {
                    routeCard
                } else {
                    searchCard
                }

                if case .failed(let message) = navigation.state {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.bad)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .screenBackground()
        .onAppear { navigation.start() }
    }

    private var mapCard: some View {
        RouteMapView(service: navigation)
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line))
    }

    // MARK: Führung

    private var guidanceView: some View {
        let g = navigation.guidance
        return VStack(spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: g.symbol)
                    .font(.system(size: 32, weight: .bold))
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.arrived ? "Ziel erreicht" : (g.meters >= 1000
                         ? String(format: "%.1f km", Double(g.meters) / 1000)
                         : "\(g.meters) m"))
                        .font(.title2.weight(.bold)).monospacedDigit()
                    Text(g.text).font(.subheadline.weight(.medium))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.onSpeed)
            .padding(16)
            .background(Theme.speed, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            mapCard

            HStack(spacing: 8) {
                StatTile(title: "Rest", value: String(format: "%.1f", g.remainingKm), unit: "km")
                StatTile(title: "Dauer", value: "\(g.remainingMin)", unit: "min")
                StatTile(title: "Ankunft",
                         value: Date().addingTimeInterval(Double(g.remainingMin) * 60).formatted(date: .omitted, time: .shortened),
                         unit: "")
            }

            if let range = scooter.rangeEstimate?.km, range < g.remainingKm * 1.15 {
                rangeWarning(range)
            }

            Button { navigation.stopNavigation() } label: {
                Text("Navigation beenden")
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Theme.bad.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(Theme.bad)
            }
        }
    }

    private func rangeWarning(_ range: Double) -> some View {
        Label("Die geschätzte Restreichweite (≈ \(Int(range.rounded())) km) ist knapp für diese Strecke.",
              systemImage: "battery.25")
            .font(.footnote)
            .foregroundStyle(Theme.warn)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.warn.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Suche

    private var searchCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField("Ziel suchen", text: $navigation.query)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .foregroundStyle(Theme.text)
                    .onChange(of: navigation.query) { _ in navigation.search() }
                if navigation.state == .searching || navigation.state == .routing {
                    ProgressView().tint(Theme.speed)
                }
            }
            .padding(12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))

            if !navigation.results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(navigation.results.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { CardDivider() }
                        Button {
                            Task { await navigation.route(to: item) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).foregroundStyle(Theme.text)
                                    Text(item.subtitle).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card(padding: 0)
            }

            mapCard
        }
    }

    // MARK: Route

    private var routeCard: some View {
        let range = scooter.rangeEstimate?.km
        let tight = range.map { $0 < navigation.distanceKm * 1.15 } ?? false
        return VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                Text(navigation.destination?.name ?? "Ziel")
                    .font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                HStack(spacing: 8) {
                    StatTile(title: "Strecke", value: String(format: "%.1f", navigation.distanceKm), unit: "km")
                    StatTile(title: "Dauer", value: "\(navigation.durationMin)", unit: "min")
                    StatTile(title: "Ankunft", value: navigation.arrival.formatted(date: .omitted, time: .shortened), unit: "")
                }
            }
            .card()

            mapCard

            if tight, let range { rangeWarning(range) }

            Button { navigation.startNavigation() } label: {
                Text("Navigation starten")
                    .font(.headline)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Theme.speed, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(Theme.onSpeed)
            }
            Button { navigation.reset() } label: {
                Text("Anderes Ziel")
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(Theme.text)
            }
        }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .card()
    }
}
