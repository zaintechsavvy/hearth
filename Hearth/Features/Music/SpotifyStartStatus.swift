import SwiftUI

/// How starting Spotify on a speaker is going, as `WakeStatus` shows it on the web: waking or starting it, a calm ask
/// to start a Google speaker by voice while Hearth listens for it, then the outcome.
struct SpotifyStartStatus: View {
    let start: SpotifyStart
    let onCancel: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            symbol.font(.footnote.weight(.semibold)).frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                Text(headline).font(.footnote.weight(.medium)).foregroundStyle(failed ? .secondary : .primary)
                if case .listening(let note) = start.phase {
                    if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
                    Text("Hearth plays your pick there as soon as it hears from it.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if case .listening = start.phase {
                Button("Cancel", action: onCancel).font(.footnote.weight(.semibold)).buttonStyle(.borderless)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var failed: Bool { if case .failed = start.phase { true } else { false } }

    private var headline: String {
        switch start.phase {
        case .waking: "Waking \(start.name)…"
        case .starting: start.title.map { "Starting \($0) on \(start.name)…" } ?? "Starting Spotify on \(start.name)…"
        case .listening: "Say “Hey Google, play Spotify” to \(start.name)"
        case .done: "Playing on \(start.name)"
        case .failed(let message): message
        }
    }

    @ViewBuilder private var symbol: some View {
        switch start.phase {
        case .waking, .starting: ProgressView().controlSize(.mini)
        case .listening: Image(systemName: "waveform").foregroundStyle(.secondary).symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
        case .done: Image(systemName: "checkmark").foregroundStyle(.green)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}
