import SwiftUI

/// A grouped player's volume: the whole group at once, keeping each speaker's balance, then each speaker on its own.
struct GroupVolume: View {
    let player: Player
    @Environment(HomeStore.self) private var store
    @Environment(MusicStore.self) private var music

    var body: some View {
        let members = Speakers.groupMembers(player, devices: store.snapshot?.devices ?? [])
        if members.count > 1, let level = Speakers.groupVolume(members) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Volume").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 4)
                VStack(alignment: .leading, spacing: 14) {
                    row("All speakers", value: level, label: "Group volume") { target in
                        for change in Speakers.groupVolumes(members, to: target) { await send(change.player, change.value) }
                    }
                    ForEach(members.filter { $0.volume != nil }, id: \.id) { member in
                        row(member.name, value: member.volume ?? 0, label: "\(member.name) volume") { await send(member, $0) }
                            .disabled(!member.can.volume)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 20, style: .continuous))
            }
        }
    }

    private func row(_ name: String, value: Double, label: String, onCommit: @escaping (Double) async -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.subheadline).lineLimit(1)
            LevelSlider(value: value, label: label, onCommit: onCommit)
        }
    }

    private func send(_ member: Player, _ value: Double) async {
        do {
            if member.id == player.id { try await music.send(member, .volume(value)) } else { try await store.send(.mediaPlayer(member), .media(.volume(value))) }
        } catch {
            Haptics.error()
        }
    }
}
