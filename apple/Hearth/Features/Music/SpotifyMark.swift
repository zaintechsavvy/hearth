import SwiftUI

/// Marks a Spotify account beside speakers. Draws the `SpotifyIcon` asset when the app bundles Spotify's official icon
/// (from Spotify's design guidelines, used unaltered), otherwise a badge in Spotify's green.
struct SpotifyMark: View {
    private static let green = Color(red: 0.118, green: 0.843, blue: 0.376)

    var body: some View {
        Group {
            if let icon = UIImage(named: "SpotifyIcon") {
                Image(uiImage: icon).resizable().scaledToFit()
            } else {
                Circle().fill(Self.green)
                    .overlay {
                        Image(systemName: "waveform").font(.system(size: 14, weight: .bold)).foregroundStyle(.black)
                    }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Spotify")
    }
}
