import SwiftUI

/// The devices muted in Activity, each with Unmute.
struct MutedList: View {
    let devices: [Device]
    let unmute: (Device) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Muted").font(.headline)
                Text("Hidden from Activity for everyone at home.").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.bottom, Space.xxs)
            ForEach(devices) { device in
                HStack(spacing: Space.s) {
                    Image(systemName: TileIcons.symbol(TileIcons.defaultStyle(device).icon))
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(device.name).font(.subheadline.weight(.medium))
                        if let room = device.room { Text(room).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: Space.s)
                    Button("Unmute") { unmute(device) }
                        .font(.subheadline.weight(.medium))
                        .buttonStyle(.glass)
                        .accessibilityLabel("Unmute \(device.name)")
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        .padding(Space.l)
        .frame(width: 320)
        .animation(Motion.gentle, value: devices.map(\.id))
        .presentationCompactAdaptation(.popover)
    }
}
