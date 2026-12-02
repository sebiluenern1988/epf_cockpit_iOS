import SwiftUI
import MapKit

/// Apple-Karte (dunkel) mit Standort, Route und Ziel. Im Cockpit-Hintergrund nicht bedienbar.
struct RouteMapView: UIViewRepresentable {
    @ObservedObject var service: NavigationService
    var interactive = true

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.overrideUserInterfaceStyle = .dark
        map.preferredConfiguration = MKStandardMapConfiguration(emphasisStyle: .muted)
        map.pointOfInterestFilter = .excludingAll
        map.showsUserLocation = true
        map.showsCompass = false
        map.isUserInteractionEnabled = interactive
        map.delegate = context.coordinator
        map.setUserTrackingMode(.followWithHeading, animated: false)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        guard coordinator.shownRoute?.polyline !== service.route?.polyline else { return }
        coordinator.shownRoute = service.route
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations.filter { !($0 is MKUserLocation) })
        if let route = service.route, let target = service.destination {
            map.addOverlay(route.polyline)
            let pin = MKPointAnnotation()
            pin.coordinate = target.coordinate
            pin.title = target.name
            map.addAnnotation(pin)
            if !service.isNavigating {
                map.setUserTrackingMode(.none, animated: false)
                map.setVisibleMapRect(route.polyline.boundingMapRect,
                                      edgePadding: UIEdgeInsets(top: 40, left: 30, bottom: 40, right: 30),
                                      animated: true)
            }
        } else {
            map.setUserTrackingMode(.followWithHeading, animated: true)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var shownRoute: NavRoute?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKPolylineRenderer(polyline: line)
            renderer.strokeColor = UIColor(Theme.speed)
            renderer.lineWidth = 6
            renderer.lineCap = .round
            renderer.lineJoin = .round
            return renderer
        }
    }
}
