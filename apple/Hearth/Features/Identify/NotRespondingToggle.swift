import SwiftUI

/// Shows or hides the devices that are not responding, which a chooser keeps below everything else.
struct NotRespondingToggle: View {
    let count: Int
    @Binding var shown: Bool

    var body: some View {
        Button {
            Haptics.tick()
            withAnimation(Motion.fade) { shown.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(shown ? "Hide not responding" : "Show \(count) not responding")
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(shown ? 180 : 0))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("show-not-responding")
    }
}
