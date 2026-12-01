import SwiftUI

/// Verlauf der Leistung: Antrieb nach oben (Bernstein), Rekuperation nach unten (Mint).
struct PowerChart: View {
    /// Leistung in Watt, ältester Wert zuerst
    let samples: [Double]

    /// Watt je Seite der Skala
    static let scale = 600.0
    /// 60 Sekunden bei zwei Werten pro Sekunde
    static let capacity = 120

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let z = h / 2
            let amp = z - 8

            ZStack(alignment: .topLeading) {
                // Hilfslinien bei ±300 W und die Nulllinie
                Path { p in
                    for v in [-300.0, 300.0] {
                        let y = z - CGFloat(v / Self.scale) * amp
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                }
                .stroke(Theme.line, lineWidth: 1)

                Path { p in
                    p.move(to: CGPoint(x: 0, y: z))
                    p.addLine(to: CGPoint(x: geo.size.width, y: z))
                }
                .stroke(Theme.muted.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

                PowerShape(samples: samples, closed: true)
                    .fill(Theme.power.opacity(0.28))
                    .mask(alignment: .top) { Rectangle().frame(height: z) }

                PowerShape(samples: samples, closed: true)
                    .fill(Theme.regen.opacity(0.32))
                    .mask(alignment: .bottom) { Rectangle().frame(height: h - z) }

                PowerShape(samples: samples, closed: false)
                    .stroke(Theme.text, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))

                Text("+600 W").position(x: 24, y: 8)
                Text("0").position(x: 6, y: z - 7)
                Text("−600 W").position(x: 24, y: h - 6)
                Text("−60 s … jetzt").position(x: geo.size.width - 40, y: h - 6)
            }
            .font(.system(size: 9))
            .foregroundStyle(Theme.muted)
        }
        .accessibilityLabel("Leistungsverlauf der letzten 60 Sekunden")
    }
}

private struct PowerShape: Shape {
    let samples: [Double]
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        guard samples.count > 1 else { return Path() }
        let n = PowerChart.capacity
        let z = rect.height / 2
        let amp = z - 8
        let offset = n - samples.count

        func point(_ i: Int) -> CGPoint {
            let x = rect.width * CGFloat(offset + i) / CGFloat(n - 1)
            let clamped = max(-PowerChart.scale, min(PowerChart.scale, samples[i]))
            return CGPoint(x: x, y: z - CGFloat(clamped / PowerChart.scale) * amp)
        }

        var path = Path()
        path.move(to: point(0))
        for i in 1..<samples.count { path.addLine(to: point(i)) }
        if closed {
            path.addLine(to: CGPoint(x: point(samples.count - 1).x, y: z))
            path.addLine(to: CGPoint(x: point(0).x, y: z))
            path.closeSubpath()
        }
        return path
    }
}
