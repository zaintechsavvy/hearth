import SwiftUI

/// Every speaker in the home as this player can reach it: its own outputs, speakers it groups with, and the rest, which
/// take the music over or, for Spotify, have Spotify moved to them. A star marks the speakers someone listens on, and
/// music tiles then show only what plays on one of those.
struct SpeakerPicker: View {
    let player: Player
    @Environment(HomeStore.self) private var store
    @Environment(MusicStore.self) private var music
    @State private var why: String?
    @State private var busy: String?
    @State private var error: String?

    var body: some View {
        let current = music.live(player)
        let speakers = Speakers.list(for: current, devices: store.snapshot?.devices ?? [], linked: music.linked)
        VStack(alignment: .leading, spacing: 12) {
            if !music.favourites.isEmpty {
                Label("Music shows only what plays on starred speakers.", systemImage: "star.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if speakers.isEmpty {
                Text("No other speakers in this home yet.").font(.subheadline).foregroundStyle(.secondary)
            }
            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 8) {
                    ForEach(speakers) { speaker in row(speaker, current: current) }
                }
            }
            if let error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ speaker: Speaker, current: Player) -> some View {
        let favourite = Speakers.isFavourite(music.favourites, speaker.name)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button { pick(speaker, current: current) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: symbol(speaker.name))
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(speaker.checked ? Color.onInk : .primary)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(speaker.checked ? Color.white : Color.primary.opacity(0.08)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(speaker.name).font(.body.weight(.medium)).lineLimit(1)
                            if let detail = detail(speaker) { Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                        if busy == speaker.id {
                            ProgressView()
                        } else if speaker.via == .unreachable {
                            Image(systemName: "info.circle").foregroundStyle(.secondary)
                        } else if speaker.checked {
                            Image(systemName: "checkmark").font(.body.weight(.semibold))
                        }
                    }
                    .opacity(speaker.via == .unreachable ? 0.6 : 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy != nil || (speaker.via == .move && current.media == nil))
                Button {
                    Haptics.tick()
                    music.toggleFavourite(speaker.name)
                } label: {
                    Image(systemName: favourite ? "star.fill" : "star")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(favourite ? Color.tile("amber") : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 40, height: 40)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(favourite ? "Remove \(speaker.name) from favourite speakers" : "Add \(speaker.name) to favourite speakers")
            }
            if why == speaker.id, let reason = speaker.reason {
                Text(reason).font(.footnote).foregroundStyle(.secondary).padding(.leading, 50)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func detail(_ speaker: Speaker) -> String? {
        let what: String? = switch speaker.via {
        case .current: "Playing here"
        case .output: nil
        case .group: speaker.grouped ? "Playing together" : "Add to the group"
        case .move: speaker.device.flatMap { $0.playing ? $0.title.map { "Playing \($0)" } : nil } ?? "Move the music here"
        case .spotify: "Move Spotify here"
        case .unreachable: "Not reachable from here"
        }
        let parts = [speaker.room != speaker.name ? speaker.room : nil, what].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func symbol(_ name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods") { return "airpodspro" }
        if lower.contains("headphone") || lower.contains("buds") { return "headphones" }
        if lower.contains("tv") || lower.contains("television") { return "tv" }
        if lower.contains("homepod") { return "homepod" }
        return "hifispeaker"
    }

    private func pick(_ speaker: Speaker, current: Player) {
        Haptics.tap()
        if speaker.via == .unreachable { why = why == speaker.id ? nil : speaker.id; return }
        why = nil
        error = nil
        busy = speaker.id
        Task {
            defer { busy = nil }
            do {
                switch speaker.via {
                case .output:
                    if let output = speaker.output { try await music.send(current, .output(output)) }
                case .group:
                    if let other = speaker.device {
                        if speaker.grouped { try await store.send(.mediaPlayer(other), .media(.unjoin)) } else { try await music.send(current, .join([other.id])) }
                    }
                case .spotify:
                    if let other = speaker.device { try await music.moveSpotify(to: other) }
                case .move:
                    if let other = speaker.device, let media = current.media {
                        try await store.send(.mediaPlayer(other), .media(.playMedia(id: media.id, type: media.type, output: nil)))
                        if current.playing { try await music.send(current, .pause) }
                    }
                case .current, .unreachable: break
                }
            } catch {
                Haptics.error()
                self.error = error.localizedDescription.isEmpty ? "That speaker did not answer." : error.localizedDescription
            }
        }
    }
}
