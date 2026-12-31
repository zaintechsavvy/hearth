import SwiftUI

/// How Hearth is reached away from home, unless one was typed in already: the address the server found, to keep or
/// change, or what makes Hearth reachable from anywhere, to do now or later.
struct AwayStep: View {
    let back: (() -> Void)?
    let done: () -> Void
    @Environment(AppModel.self) private var app
    @State private var address = ""

    private var found: Bool { app.awayFound && !app.away.isEmpty }
    private var url: URL? { APIClient.normalize(address) }
    private var valid: Bool { address.trimmingCharacters(in: .whitespaces).isEmpty || url != nil }

    var body: some View {
        OnboardingPage(
            symbol: .system("globe"),
            title: "Use Hearth away from home",
            subtitle: found
                ? "Hearth uses this address when you're out. Change it if you reach home another way."
                : "Install the Tailscale add-on in Home Assistant and the Tailscale app on this phone, and Hearth finds the way automatically.",
            back: back,
            primary: OnboardingAction(title: "Continue", id: "awayContinue", enabled: valid) {
                Haptics.tap()
                save()
                done()
            },
            secondary: found ? nil : OnboardingAction(title: "Set up later", id: "awayLater", action: done)
        ) {
            VStack(spacing: Space.xs) {
                OnboardingGroup {
                    OnboardingField(title: "Away address (optional)", text: $address, content: .URL, keyboard: .URL)
                        .submitLabel(.continue)
                        .onSubmit { if valid { save(); done() } }
                        .accessibilityIdentifier("awayAddress")
                }
                OnboardingNote(valid ? "A Tailscale, Nabu Casa or your own domain address." : "Enter an address, like home.tail1234.ts.net.", error: !valid)
                if url != nil { ConnectionTest(label: "Away", address: address) }
                if HearthProbe.usesTailscale(url) { TailscaleHelp() }
                if !found {
                    OnboardingGroup {
                        Link(destination: URL(string: "https://tailscale.com/download")!) {
                            OnboardingRow(symbol: "arrow.down.circle", title: "Get Tailscale", detail: "tailscale.com", accessory: .chevron)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("awayTailscale")
                    }
                    .padding(.top, Space.s)
                }
            }
            .animation(Motion.fade, value: valid)
        }
        .onAppear { if address.isEmpty { address = app.away } }
    }

    /// Keeps a changed address as typed in, so a newer one the server finds no longer replaces it.
    private func save() {
        let typed = url?.absoluteString ?? ""
        guard typed != app.away else { return }
        app.remember(away: url)
    }
}
