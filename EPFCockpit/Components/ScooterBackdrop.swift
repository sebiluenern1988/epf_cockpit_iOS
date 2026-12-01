import SwiftUI
import UIKit

/// Hintergrund des Cockpits. Liegt im Asset-Katalog ein Bild namens "ScooterBackground"
/// (Foto des EPF-2 Pro), wird es abgedunkelt gezeigt, sonst eine Linienzeichnung des Scooters.
struct ScooterBackdrop: View {
    private let photo = UIImage(named: "ScooterBackground")

    var body: some View {
        ZStack {
            Theme.bg
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .opacity(0.32)
            } else {
                ScooterLineArt()
                    .stroke(Theme.speed.opacity(0.14),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .aspectRatio(1.5, contentMode: .fit)
                    .padding(.horizontal, 10)
                    .offset(y: 120)
            }
            LinearGradient(colors: [Theme.bg.opacity(0.9), Theme.bg.opacity(0.2), Theme.bg.opacity(0.9)],
                           startPoint: .top, endPoint: .bottom)
        }
        .clipped()
        .ignoresSafeArea()
    }
}

/// Einfache Seitenansicht eines Tretrollers mit Elektroantrieb.
struct ScooterLineArt: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        let wheel = r.height * 0.17
        var path = Path()
        // Räder
        path.addEllipse(in: CGRect(x: p(0.14, 0.78).x - wheel, y: p(0.14, 0.78).y - wheel, width: wheel * 2, height: wheel * 2))
        path.addEllipse(in: CGRect(x: p(0.86, 0.78).x - wheel, y: p(0.86, 0.78).y - wheel, width: wheel * 2, height: wheel * 2))
        // Trittbrett
        path.move(to: p(0.14, 0.78)); path.addLine(to: p(0.30, 0.66))
        path.addLine(to: p(0.74, 0.66)); path.addLine(to: p(0.86, 0.78))
        // Lenkstange
        path.move(to: p(0.80, 0.70)); path.addLine(to: p(0.74, 0.12))
        path.move(to: p(0.66, 0.10)); path.addLine(to: p(0.82, 0.10))
        // Schutzblech hinten
        path.move(to: p(0.06, 0.68)); path.addQuadCurve(to: p(0.22, 0.62), control: p(0.12, 0.58))
        return path
    }
}
