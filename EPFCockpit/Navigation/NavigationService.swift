import SwiftUI
import Combine
import CoreLocation
import MapKit
import AVFoundation

/// Standort für Zielsuche, Routenführung und Kartenansicht.
final class LocationHelper: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var last: CLLocation?
    @Published private(set) var status: CLAuthorizationStatus = .notDetermined
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .otherNavigation
        manager.allowsBackgroundLocationUpdates = true      // Navigation bei gesperrtem Bildschirm
        manager.pausesLocationUpdatesAutomatically = false
        status = manager.authorizationStatus
    }

    func start() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.startUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways { manager.startUpdatingLocation() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        last = locations.last
    }
}

/// Zielsuche, Routenberechnung und Routenführung mit Apple Karten (MapKit). Kein Konto, kein Token.
///
/// MapKit liefert Karte, Suche und Route samt Abbiegeschritten, aber keine fertige Navigationsoberfläche.
/// Banner, Fortschritt, Neuberechnung und Sprachansagen sind deshalb hier selbst gebaut.
@MainActor
final class NavigationService: ObservableObject {
    enum State: Equatable {
        case idle, searching, routing, ready
        case failed(String)
    }

    struct Destination: Identifiable {
        let id = UUID()
        let name: String
        let subtitle: String
        let coordinate: CLLocationCoordinate2D
    }

    struct Guidance: Equatable {
        var symbol = "arrow.up"
        var text = ""
        var meters = 0
        var remainingKm = 0.0
        var remainingMin = 0
        var arrived = false
    }

    @Published var query = ""
    @Published private(set) var results: [Destination] = []
    @Published private(set) var destination: Destination?
    @Published private(set) var route: MKRoute?
    @Published private(set) var state: State = .idle
    @Published private(set) var distanceKm = 0.0
    @Published private(set) var durationMin = 0
    @Published private(set) var isNavigating = false
    @Published private(set) var guidance = Guidance()
    @Published var voiceEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "navVoice") }
    }

    let location = LocationHelper()

    private var searchTask: Task<Void, Never>?
    private var cancellable: AnyCancellable?
    private var cumulative: [Double] = []      // Strecke entlang der Route je Polylinien-Punkt (m)
    private var stepEnds: [Double] = []        // Ende jedes Abbiegeschritts (m)
    private var spoken: Set<String> = []
    private var lastReroute = Date.distantPast
    private let speech = AVSpeechSynthesizer()

    init() {
        voiceEnabled = (UserDefaults.standard.object(forKey: "navVoice") as? Bool) ?? true
    }

    func start() { location.start() }

    var arrival: Date { Date().addingTimeInterval(Double(durationMin) * 60) }

    // MARK: Suche

    func search() {
        searchTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { results = []; state = .idle; return }
        state = .searching
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)   // Eingabe entprellen
            guard !Task.isCancelled else { return }
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            if let here = location.last {
                request.region = MKCoordinateRegion(center: here.coordinate,
                                                    latitudinalMeters: 30_000, longitudinalMeters: 30_000)
            }
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard !Task.isCancelled else { return }
                results = response.mapItems.prefix(8).map {
                    Destination(name: $0.name ?? "Ziel",
                                subtitle: $0.placemark.title ?? "",
                                coordinate: $0.placemark.coordinate)
                }
                state = .idle
            } catch {
                if !Task.isCancelled { state = .failed("Suche fehlgeschlagen: \(error.localizedDescription)") }
            }
        }
    }

    // MARK: Route

    func route(to target: Destination) async {
        destination = target
        results = []
        guard location.last != nil else {
            state = .failed("Dein Standort ist noch unbekannt. Bitte Standortfreigabe prüfen.")
            return
        }
        state = .routing
        do {
            let found = try await calculateRoute(to: target.coordinate)
            route = found
            prepare(found)
            distanceKm = found.distance / 1000
            durationMin = Int((found.expectedTravelTime / 60).rounded())
            state = .ready
        } catch {
            state = .failed("Route nicht gefunden: \(error.localizedDescription)")
        }
    }

    private func calculateRoute(to coordinate: CLLocationCoordinate2D) async throws -> MKRoute {
        let request = MKDirections.Request()
        request.source = MKMapItem.forCurrentLocation()
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        // Der E-Scooter fährt wie ein Fahrrad. Ältere iOS-Versionen kennen kein Radprofil, dann Fußweg-Route.
        if #available(iOS 26.0, *) {
            request.transportType = .cycling
        } else {
            request.transportType = .walking
        }
        let response = try await MKDirections(request: request).calculate()
        guard let first = response.routes.first else { throw URLError(.resourceUnavailable) }
        return first
    }

    /// Streckenprofil der Route für Fortschritt und Abbiegeschritte vorbereiten.
    private func prepare(_ route: MKRoute) {
        let points = route.polyline.points()
        var total = 0.0
        cumulative = [0]
        for i in 1..<max(route.polyline.pointCount, 1) {
            total += MKMetersBetweenMapPoints(points[i - 1], points[i])
            cumulative.append(total)
        }
        var end = 0.0
        stepEnds = route.steps.map { end += $0.distance; return end }
    }

    // MARK: Führung

    func startNavigation() {
        guard route != nil else { return }
        spoken = []
        isNavigating = true
        configureAudio()
        update(with: location.last)
        cancellable = location.$last.sink { [weak self] loc in
            Task { @MainActor in self?.update(with: loc) }
        }
    }

    func stopNavigation() {
        cancellable = nil
        speech.stopSpeaking(at: .immediate)
        isNavigating = false
        reset()
    }

    func reset() {
        searchTask?.cancel()
        cancellable = nil
        query = ""
        results = []
        destination = nil
        route = nil
        distanceKm = 0
        durationMin = 0
        guidance = Guidance()
        state = .idle
        isNavigating = false
    }

    private func update(with loc: CLLocation?) {
        guard isNavigating, let loc, let route, let target = destination else { return }
        let points = route.polyline.points()
        let here = MKMapPoint(loc.coordinate)

        // Nächster Routenpunkt = Fortschritt
        var best = 0
        var bestDistance = Double.greatestFiniteMagnitude
        for i in 0..<route.polyline.pointCount {
            let d = MKMetersBetweenMapPoints(here, points[i])
            if d < bestDistance { bestDistance = d; best = i }
        }

        // Abgekommen: neu berechnen (höchstens alle 10 s)
        if bestDistance > 60, Date().timeIntervalSince(lastReroute) > 10 {
            lastReroute = Date()
            speak("Route wird neu berechnet.", key: "reroute\(Date().timeIntervalSince1970)")
            Task {
                if let fresh = try? await calculateRoute(to: target.coordinate) {
                    self.route = fresh
                    self.prepare(fresh)
                    self.spoken = []
                }
            }
            return
        }

        let progress = cumulative.indices.contains(best) ? cumulative[best] : 0
        let totalLength = cumulative.last ?? route.distance
        let remaining = max(0, totalLength - progress)
        let speed = max(loc.speed, 3.3)    // mindestens 12 km/h für die Restzeit
        var g = Guidance(remainingKm: remaining / 1000, remainingMin: Int((remaining / speed / 60).rounded()))

        if remaining < 25 {
            g.arrived = true
            g.symbol = "flag.checkered"
            g.text = "Ziel erreicht"
            guidance = g
            speak("Sie haben Ihr Ziel erreicht.", key: "arrived")
            return
        }

        // Aktueller Schritt: der erste, der noch nicht zu Ende ist. Anweisung = Beginn des nächsten.
        let index = stepEnds.firstIndex { $0 > progress + 1 } ?? max(stepEnds.count - 1, 0)
        let nextIndex = min(index + 1, route.steps.count - 1)
        let distanceToNext = max(0, (stepEnds.indices.contains(index) ? stepEnds[index] : totalLength) - progress)
        let text = index + 1 < route.steps.count ? route.steps[nextIndex].instructions : "Dem Verlauf der Straße folgen"
        g.text = text
        g.meters = Int((distanceToNext / 10).rounded()) * 10
        g.symbol = Self.symbol(for: text)
        guidance = g

        if !text.isEmpty {
            if distanceToNext < 220 && distanceToNext >= 90 {
                speak("In 200 Metern \(text)", key: "\(nextIndex)-200")
            } else if distanceToNext < 60 {
                speak(text, key: "\(nextIndex)-now")
            }
        }
    }

    static func symbol(for instruction: String) -> String {
        let t = instruction.lowercased()
        if t.contains("ziel") || t.contains("destination") || t.contains("arrive") { return "flag.checkered" }
        if t.contains("rechts") || t.contains("right") { return "arrow.turn.up.right" }
        if t.contains("links") || t.contains("left") { return "arrow.turn.up.left" }
        if t.contains("wenden") || t.contains("u-turn") { return "arrow.uturn.down" }
        return "arrow.up"
    }

    // MARK: Sprachansagen

    private func configureAudio() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func speak(_ text: String, key: String) {
        guard voiceEnabled, !spoken.contains(key) else { return }
        spoken.insert(key)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "de-DE")
        speech.speak(utterance)
    }
}
