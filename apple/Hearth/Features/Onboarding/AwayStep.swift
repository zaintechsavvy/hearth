import SwiftUI

/// Shown when the server found no away address: what makes Hearth reachable from anywhere, to do now or later.
struct AwayStep: View {
    let back: (() -> Void)?
    let done: () -> Void

    var body: some View {
        OnboardingPage(
            symbol: .system("globe"),
            title: "Use Hearth away from home",
            subtitle: "Install the Tailscale add-on in Home Assistant and the Tailscale app on this phone, and Hearth finds the way automatically.",
            back: back,
            primary: OnboardingAction(title: "Continue", id: "awayContinue") {
                Haptics.tap()
                done()
            },
            secondary: OnboardingAction(title: "Set up later", id: "awayLater", action: done)
        ) {
            OnboardingGroup {
                Link(destination: URL(string: "https://tailscale.com/download")!) {
                    OnboardingRow(symbol: "arrow.down.circle", title: "Get Tailscale", detail: "tailscale.com", accessory: .chevron)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("awayTailscale")
            }
        }
    }
}
