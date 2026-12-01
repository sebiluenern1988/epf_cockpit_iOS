import SwiftUI

/// Dunkles Instrumenten-Design. Drei Ringe, drei Farben:
/// Tempo = Cyan, Leistung = Bernstein (Rekuperation = Mint), Akku = Eisweiß.
enum Theme {
    static let bg = Color(red: 0.043, green: 0.051, blue: 0.071)        // #0B0D12
    static let surface = Color(red: 0.078, green: 0.094, blue: 0.129)   // #141821
    static let surface2 = Color(red: 0.106, green: 0.125, blue: 0.169)  // #1B202B
    static let line = Color(red: 0.145, green: 0.169, blue: 0.220)      // #252B38
    static let track = Color(red: 0.122, green: 0.145, blue: 0.196)     // #1F2532

    static let text = Color(red: 0.933, green: 0.945, blue: 0.965)      // #EEF1F6
    static let muted = Color(red: 0.541, green: 0.576, blue: 0.651)     // #8A93A6

    static let speed = Color(red: 0.235, green: 0.835, blue: 1.0)       // #3CD5FF
    static let power = Color(red: 1.0, green: 0.624, blue: 0.180)       // #FF9F2E
    static let regen = Color(red: 0.239, green: 0.863, blue: 0.592)     // #3DDC97
    static let battery = Color(red: 0.914, green: 0.933, blue: 0.984)   // #E9EEFB
    static let warn = Color(red: 1.0, green: 0.690, blue: 0.125)        // #FFB020
    static let bad = Color(red: 1.0, green: 0.361, blue: 0.341)         // #FF5C57

    /// Textfarbe auf der cyanfarbenen Auswahl im Segment-Picker
    static let onSpeed = Color(red: 0.016, green: 0.125, blue: 0.165)
}

extension View {
    /// Karte mit Fläche, feiner Kontur und weichen Ecken.
    func card(padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line))
    }

    func screenBackground() -> some View {
        background(Theme.bg.ignoresSafeArea())
    }
}
