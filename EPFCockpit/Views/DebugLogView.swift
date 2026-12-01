import SwiftUI

/// Zeigt gesendete und empfangene Daten. Beim ersten Test mit einem anderen Modell
/// als dem Pulse Plus (z. B. EPF-2 Pro) das wichtigste Werkzeug.
struct DebugLogView: View {
    @ObservedObject private var log = DebugLog.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(Array(log.lines.enumerated()), id: \.offset) { item in
                Text(item.element)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            }
            .listStyle(.plain)
            .navigationTitle("Debug-Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Leeren") { log.clear() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        ShareLink(item: log.lines.joined(separator: "\n"))
                        Button("Fertig") { dismiss() }
                    }
                }
            }
        }
    }
}
