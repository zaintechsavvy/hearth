import SwiftUI

/// Every speaker in the home as this player can reach it: its own outputs, speakers it groups with, and the rest, which
/// take the music over or, for Spotify, have Spotify moved to them, waking an idle Google speaker or asking for it by
/// voice. A group's volume sits under its speakers, all at once and per speaker. A star marks the speakers someone listens on, and music tiles then show only what plays on one of those.
struct SpeakerPicker: View {
    let player: Player
    @Environment(HomeStore.self) private var store
    @Environment(MusicStore.self) private var music
    @State private var why: String?
    @State private var busy: String?
    @State private var error: String?

    var body: some View {
        let current = music.live(player)
        let speakers = Speakers.list(for: current, devices: store.snapshot?.devices ?? [], linked: music.linked, spotify: music.movesBySpotify(current), wake: music.wake)
        let playing = speakers.filter(\.checked)
        let others = speakers.filter { !$0.checked }
        VStack(alignment: .leading, spacing: 22) {
            if speakers.isEmpty {
                LibraryNote(title: "No other speakers yet", text: "Speakers added to this home show up here.", symbol: "hifispeaker")
            }
            group(current.group.count > 1 ? "Playing together" : "Playing on", playing, current: current, active: true)
            if current.group.count > 1 { GroupVolume(player: current) }
            group("Other speakers", others, current: current)
            if !music.favourites.isEmpty {
                Label("Music shows only what plays on starred speakers.", systemImage: "star.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red)
            }
            wakeHint(speakers)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.calm, value: why)
        .animation(.calm, value: busy)
        .animation(.calm, value: music.start)
        .task { await music.loadWake() }
    }

    /// How Hearth starts Spotify on idle Google speakers, when one is listed.
    @ViewBuilder private func wakeHint(_ speakers: [Speaker]) -> some View {
        if let wake = music.wake, let woken = speakers.first(where: { [.wake, .voice].contains($0.via) && $0.device.map { Speakers.isCast($0, wake) } == true })?.device {
            let method = wake.methods[woken.integrationId] ?? nil
            Label(method == "spotcast" ? "Waking Google speakers with Spotcast." : method == "assistant" ? "Waking Google speakers with Google Assistant." : "Waking Google speakers with your voice.", systemImage: "wave.3.right")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func group(_ title: String, _ speakers: [Speaker], current: Player, active: Bool = false) -> some View {
        if !speakers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 4)
                VStack(spacing: 0) {
                    ForEach(Array(speakers.enumerated()), id: \.element.id) { index, speaker in
                        if index > 0 { Divider().padding(.leading, 66) }
                        row(speaker, current: current)
                    }
                }
                .background(Color.primary.opacity(active ? 0.1 : 0.05), in: .rect(cornerRadius: 20, style: .continuous))
            }
        }
    }

    private func row(_ speaker: Speaker, current: Player) -> some View {
        let favourite = Speakers.isFavourite(music.favourites, speaker.name)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Button { pick(speaker, current: current) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: symbol(speaker.name))
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(speaker.checked ? Color(uiColor: .systemBackground) : .primary)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(speaker.checked ? Color(uiColor: .label) : Color.primary.opacity(0.08)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(speaker.name).font(.body.weight(speaker.checked ? .semibold : .regular)).lineLimit(1)
                            if let detail = detail(speaker) { Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                        if busy == speaker.id {
                            ProgressView()
                        } else if speaker.via == .unreachable {
                            Image(systemName: "info.circle").foregroundStyle(.secondary)
                        } else if speaker.via == .group {
                            Image(systemName: speaker.grouped ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(speaker.grouped ? .primary : .tertiary)
                        } else if speaker.checked {
                            Image(systemName: "checkmark").font(.body.weight(.semibold))
                        }
                    }
                    .opacity(speaker.via == .unreachable ? 0.55 : 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("speaker:\(speaker.name)")
                .disabled(busy != nil || music.start?.busy == true || (speaker.via == .move && current.media == nil))
                Button {
                    Haptics.tick()
                    music.toggleFavourite(speaker.name)
                } label: {
                    Image(systemName: favourite ? "star.fill" : "star")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(favourite ? Color.tile("amber") : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(favourite ? "Remove \(speaker.name) from favourite speakers" : "Add \(speaker.name) to favourite speakers")
            }
            if why == speaker.id, let reason = speaker.reason {
                Text(reason).font(.footnote).foregroundStyle(.secondary).padding(.leading, 54).padding(.bottom, 6).transition(.opacity)
            }
            if let start = music.start, start.key == speaker.id {
                SpotifyStartStatus(start: start, onCancel: music.cancelStart).padding(.leading, 54).padding(.trailing, 12).padding(.vertical, 6).transition(.opacity)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(speaker.checked ? .isSelected : [])
    }

    private func detail(_ speaker: Speaker) -> String? {
        let what: String? = switch speaker.via {
        case .current: "Playing here"
        case .output: nil
        case .group: speaker.grouped ? "Playing together" : "Add to the group"
        case .move: speaker.device.flatMap { $0.playing ? $0.title.map { "Playing \($0)" } : nil } ?? "Move the music here"
        case .spotify, .wake, .voice: "Move Spotify here"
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
        if [.spotify, .wake, .voice].contains(speaker.via), let other = speaker.device { return music.moveSpotify(to: other, via: speaker.via, key: speaker.id) }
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
                case .move:
                    if let other = speaker.device, let media = current.media {
                        try await store.send(.mediaPlayer(other), .media(.playMedia(id: media.id, type: media.type, output: nil)))
                        if current.playing { try await music.send(current, .pause) }
                    }
                case .current, .spotify, .wake, .voice, .unreachable: break
                }
            } catch {
                Haptics.error()
                self.error = error.localizedDescription.isEmpty ? "That speaker did not answer." : error.localizedDescription
            }
        }
    }
}
