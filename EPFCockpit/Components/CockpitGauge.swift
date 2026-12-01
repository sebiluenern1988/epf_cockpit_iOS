import SwiftUI

/// Kombinierte Kreisanzeige aus drei konzentrischen Ringen:
/// außen Tempo, Mitte Leistung (rechts Antrieb, links Rekuperation), innen Akku.
/// Alle Ringe überspannen 270°, die Öffnung liegt unten.
struct CockpitGauge: View {
    let speedKmh: Double
    let powerWatts: Double
    let batteryPercent: Int

    /// km/h am Ende des äußeren Rings
    static let speedScale = 25.0
    /// Watt je Seite des mittleren Rings
    static let powerScale = 600.0

    private func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }

    private var speedFraction: Double { clamp(speedKmh / Self.speedScale) }
    private var drivePower: Double { clamp(powerWatts / Self.powerScale) }
    private var regenPower: Double { clamp(-powerWatts / Self.powerScale) }
    private var batteryFraction: Double { clamp(Double(batteryPercent) / 100) }
    private var isRegen: Bool { powerWatts < -4 }
    private var batteryColor: Color {
        batteryPercent <= 15 ? Theme.bad : (batteryPercent <= 30 ? Theme.warn : Theme.battery)
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let s = size / 312   // Maßstab: Ring-Radien sind für eine Breite von 312 entworfen

            ZStack {
                ticks(scale: s)

                track(radius: 134 * s, width: 14 * s)
                track(radius: 112 * s, width: 10 * s)
                track(radius: 94 * s, width: 7 * s)

                arc(from: 0, to: speedFraction, radius: 134 * s, width: 14 * s, color: Theme.speed)
                arc(from: 0.5, to: 0.5 + 0.5 * drivePower, radius: 112 * s, width: 10 * s, color: Theme.power)
                arc(from: 0.5 - 0.5 * regenPower, to: 0.5, radius: 112 * s, width: 10 * s, color: Theme.regen)
                arc(from: 0, to: batteryFraction, radius: 94 * s, width: 7 * s, color: batteryColor, glow: false)

                // Nullmarke des Leistungsrings (12 Uhr)
                Rectangle()
                    .fill(Theme.muted.opacity(0.7))
                    .frame(width: 1.2, height: 14 * s)
                    .offset(y: -(112 * s + 0))

                center(size: size)
                batteryLabel(size: size)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.3), value: speedKmh)
            .animation(.easeOut(duration: 0.3), value: powerWatts)
            .animation(.easeOut(duration: 0.6), value: batteryPercent)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tempo \(String(format: "%.1f", speedKmh)) Kilometer pro Stunde, "
                            + "\(isRegen ? "Rekuperation" : "Leistung") \(Int(abs(powerWatts).rounded())) Watt, "
                            + "Akku \(batteryPercent) Prozent")
    }

    // MARK: Ringe

    private func track(radius: CGFloat, width: CGFloat) -> some View {
        Circle()
            .trim(from: 0, to: 0.75)
            .stroke(Theme.track, style: StrokeStyle(lineWidth: width, lineCap: .round))
            .frame(width: radius * 2, height: radius * 2)
            .rotationEffect(.degrees(135))
    }

    /// Zeichnet einen Abschnitt des 270°-Rings. `a` und `b` sind Anteile von 0...1,
    /// 0 = unten links, 0.5 = oben, 1 = unten rechts.
    @ViewBuilder
    private func arc(from a: Double, to b: Double, radius: CGFloat, width: CGFloat,
                     color: Color, glow: Bool = true) -> some View {
        if b - a > 0.004 {
            Circle()
                .trim(from: a * 0.75, to: b * 0.75)
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .frame(width: radius * 2, height: radius * 2)
                .rotationEffect(.degrees(135))
                .shadow(color: glow ? color.opacity(0.55) : .clear, radius: glow ? 6 : 0)
        }
    }

    private func ticks(scale s: CGFloat) -> some View {
        Canvas { context, canvasSize in
            let c = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            for i in 0...10 {
                let major = i % 2 == 0
                let angle = Angle.degrees(135 + 270 * Double(i) / 10).radians
                let r1 = 147 * s
                let r2 = (major ? 154 : 151) * s
                var path = Path()
                path.move(to: CGPoint(x: c.x + r1 * CGFloat(cos(angle)), y: c.y + r1 * CGFloat(sin(angle))))
                path.addLine(to: CGPoint(x: c.x + r2 * CGFloat(cos(angle)), y: c.y + r2 * CGFloat(sin(angle))))
                context.stroke(path, with: .color(Theme.muted.opacity(major ? 0.8 : 0.4)),
                               lineWidth: major ? 1.6 : 1)
            }
        }
    }

    // MARK: Beschriftung

    private func center(size: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(String(format: "%.1f", speedKmh))
                .font(.system(size: size * 0.19, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("KM/H")
                .font(.system(size: size * 0.038, weight: .medium))
                .tracking(1.5)
                .foregroundStyle(Theme.muted)
            HStack(spacing: 6) {
                Text(isRegen ? "REKUP." : "LEISTUNG")
                    .font(.system(size: size * 0.032, weight: .medium))
                    .tracking(1)
                Text("\(isRegen ? "↺ " : "")\(Int(abs(powerWatts).rounded())) W")
                    .font(.system(size: size * 0.052, weight: .semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(isRegen ? Theme.regen : Theme.power)
            .padding(.top, size * 0.03)
        }
        .frame(width: size * 0.5)
        .offset(y: -size * 0.03)
    }

    private func batteryLabel(size: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text("\(batteryPercent)%")
                .font(.system(size: size * 0.07, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            Text("AKKU")
                .font(.system(size: size * 0.032, weight: .medium))
                .tracking(1)
                .foregroundStyle(Theme.muted)
        }
        .offset(y: size * 0.34)
    }
}

struct GaugeLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            item("Tempo", Theme.speed)
            item("Leistung", Theme.power)
            item("Rekuperation", Theme.regen)
            item("Akku", Theme.battery)
        }
        .font(.caption)
        .foregroundStyle(Theme.muted)
        .frame(maxWidth: .infinity)
    }

    private func item(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
        }
    }
}
