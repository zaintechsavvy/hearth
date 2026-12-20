import SwiftUI

/// What tapping an Activity line offers: muting its device, which hides its changes from Activity, the Activity tile
/// and widget for everyone at home, as the web's mute button does. Alerts are not affected. It wears the line's own
/// name and icon, which are its tile's.
struct MuteOptions: View {
    let entry: ActivityEntry
    let device: Device?
    let symbol: String
    let mute: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.secondary.opacity(0.12)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.name).font(.headline)
                    if let room = entry.room ?? device?.room { Text(room).font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            Button(action: mute) {
                Label("Mute in Activity", systemImage: "bell.slash").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            Text("Its changes stop showing in Activity for everyone at home. Alerts still come.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.l)
        .frame(width: 320)
        .presentationCompactAdaptation(.popover)
    }
}
