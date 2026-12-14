import SwiftUI

/// Ask Hearth as a glass circle of its own, where the tab bar has no place for it: an iPad's corner and a wall tablet's.
struct AskHearthButton: View {
    static let clearance: CGFloat = 56 + Space.l + Space.l

    var size: CGFloat = 56
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "apple.intelligence").font(size > 50 ? .title3 : .body).frame(width: size, height: size).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Ask Hearth")
    }
}
