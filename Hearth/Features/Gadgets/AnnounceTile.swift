import SwiftUI

/// Type a message and the chosen speakers say it out loud, through Home Assistant's text to speech.
struct AnnounceTile: View {
    let tile: Tile
    @Environment(\.openTile) private var open
    @State private var height: CGFloat = 400

    var body: some View {
        AnnounceForm(tile: tile, compact: true, roomy: height > 280)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .tileSurface(.rest)
            .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
    }
}

struct AnnounceForm: View {
    let tile: Tile
    var compact = false
    var roomy = true
    @Environment(HomeStore.self) private var store
    @State private var message = ""
    @State private var status: String?
    @State private var pending = false
    @State private var picked: [String]?

    private static let quick = ["Dinner is ready", "Time to go", "Five minutes", "Lights out soon"]
    private var speakers: [Device] { (store.snapshot?.devices ?? []).filter { $0.kind == "media_player" && $0.available } }
    private var targets: [String] {
        let chosen = (picked ?? tile.options.speakers ?? []).filter { id in speakers.contains { $0.id == id } }
        return chosen.isEmpty ? speakers.prefix(1).map(\.id) : chosen
    }

    var body: some View {
        if speakers.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "megaphone").font(.title2).foregroundStyle(.secondary)
                Text("No speakers yet").font(.subheadline.weight(.medium))
                Text("Speakers from Home Assistant show up here.").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: compact ? 10 : 18) {
                HStack(spacing: 8) {
                    TextField("Say something to the house", text: $message)
                        .font(.subheadline)
                        .submitLabel(.send)
                        .onSubmit { say(message) }
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                        .onChange(of: message) { status = nil }
                    Button(pending ? "Saying" : "Say it") { say(message) }
                        .font(.subheadline.weight(.medium))
                        .buttonStyle(.glassProminent)
                        .tint(.onInk)
                        .disabled(pending || message.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                section(compact ? nil : "Quick messages") {
                    ForEach(roomy ? Self.quick : Array(Self.quick.prefix(2)), id: \.self) { text in ChoiceChip(label: text) { say(text) } }
                }
                if roomy {
                    section(compact ? nil : "Speakers") {
                        ForEach(speakers) { speaker in
                            ChoiceChip(label: speaker.name, symbol: "hifispeaker", selected: targets.contains(speaker.id)) {
                                picked = targets.contains(speaker.id) ? targets.filter { $0 != speaker.id } : targets + [speaker.id]
                            }
                        }
                    }
                }
                if let status { Text(status).font(.caption).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }
            .disabled(pending)
        }
    }

    @ViewBuilder private func section(_ title: String?, @ViewBuilder _ content: () -> some View) -> some View {
        if let title {
            SheetSection(title: title) { FlowLayout(spacing: 8) { content() } }
        } else {
            FlowLayout(spacing: 6) { content() }.controlSize(.small)
        }
    }

    private func say(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !targets.isEmpty else { return }
        pending = true
        Haptics.tap()
        Task {
            var failure: String?
            for id in targets {
                guard let speaker = store.snapshot?.device(id) else { continue }
                do { try await store.send(speaker, .announce(text)) } catch { failure = error.localizedDescription }
            }
            pending = false
            if let failure { Haptics.error(); status = failure } else {
                Haptics.success()
                status = "Said on \(targets.count) \(targets.count == 1 ? "speaker" : "speakers")"
                message = ""
            }
        }
    }
}
