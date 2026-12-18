import SwiftUI

/// What already brings this home's devices to Hearth, and the ways to add to it: a connection on the server, opened in
/// Settings' Connections, and Apple Home on this device, which asks for permission only after its primer.
struct HomeStep: View {
    let back: (() -> Void)?
    let appleHome: () -> Void
    let done: () -> Void
    @Environment(HomeStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var connecting = false

    private var integrations: [IntegrationStatus] { store.snapshot?.integrations ?? [] }
    private var homeKit: HomeKitDevices { .shared }
    private var anything: Bool { !integrations.isEmpty || homeKit.enabled && homeKit.access == .allowed }

    var body: some View {
        OnboardingPage(
            symbol: .system("house"),
            title: "Bring your home in",
            subtitle: anything ? "Hearth already shows what these connect." : "Home Assistant, Matter or Apple Home.",
            back: back,
            primary: anything
                ? OnboardingAction(title: "Continue", id: "homeContinue") { Haptics.tap(); done() }
                : OnboardingAction(title: "Connect Home Assistant", id: "setupConnections", hint: "Or a Matter server, on your Hearth") { Haptics.tap(); connecting = true },
            secondary: anything ? nil : OnboardingAction(title: "Not now", id: "onboardingLater", action: done)
        ) {
            VStack(spacing: Space.xs) {
                OnboardingGroup {
                    ForEach(integrations, id: \.id) { integration in
                        OnboardingRow(symbol: Connection.symbol(integration.kind ?? ""), title: integration.name, detail: Self.status(integration), accessory: integration.ok ? .check : nil)
                    }
                    appleHomeRow
                }
                OnboardingNote("You can add more in Settings.")
            }
            .animation(Motion.fade, value: integrations.map(\.id))
            .animation(Motion.fade, value: homeKit.access)
        }
        .connectionsSheet($connecting)
    }

    @ViewBuilder private var appleHomeRow: some View {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        if homeKit.enabled, homeKit.access == .allowed {
            OnboardingRow(symbol: "homekit", title: "Apple Home", detail: "\(homeKit.devices.count) \(homeKit.devices.count == 1 ? "accessory" : "accessories") on this \(device)", accessory: .check)
        } else if homeKit.enabled, [.denied, .restricted].contains(homeKit.access) {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                OnboardingRow(symbol: "homekit", title: "Apple Home", detail: "Turn on in Settings", accessory: .chevron)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("setupAppleHome")
        } else {
            Button { Haptics.tap(); appleHome() } label: {
                OnboardingRow(symbol: "homekit", title: "Apple Home", detail: "From the Home app on this \(device)", accessory: .chevron)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("setupAppleHome")
        }
    }

    private static func status(_ integration: IntegrationStatus) -> String {
        guard integration.ok else { return integration.error ?? "Not answering" }
        if integration.hostsHearth { return "Connected automatically — Hearth runs inside it" }
        return integration.deviceCount.map { "\($0) \($0 == 1 ? "device" : "devices")" } ?? "Connected"
    }
}

extension View {
    /// Settings' Connections in a sheet, to add a connection without leaving the screen.
    func connectionsSheet(_ shown: Binding<Bool>) -> some View { modifier(ConnectionsSheet(shown: shown)) }
}

private struct ConnectionsSheet: ViewModifier {
    @Binding var shown: Bool
    @Environment(HomeStore.self) private var store
    @State private var model: SettingsModel?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $shown) {
                if let model {
                    NavigationStack {
                        SettingsDetail(section: .connections)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { shown = false } } }
                    }
                    .environment(model)
                    .task { await model.load() }
                }
            }
            .onAppear { model = model ?? SettingsModel(store: store) }
    }
}

/// Why Hearth asks for Apple Home before iOS does, with one way on. Continue switches Apple Home on, which brings up the
/// system's prompt; a refusal turns the button into a way to Settings.
struct AppleHomePrimer: View {
    let back: () -> Void
    let done: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var asked = false

    private var homeKit: HomeKitDevices { .shared }
    private var refused: Bool { homeKit.enabled && [.denied, .restricted].contains(homeKit.access) }

    var body: some View {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        OnboardingPage(
            symbol: .system("homekit"),
            title: "Apple Home",
            subtitle: refused ? "Hearth isn't allowed to use Apple Home yet." : "Your accessories, on this \(device) only.",
            back: back,
            primary: OnboardingAction(title: refused ? "Turn on in Settings" : "Continue", id: "appleHomeContinue", enabled: !(asked && homeKit.access == .asking)) {
                Haptics.tap()
                if refused {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } else {
                    asked = true
                    homeKit.enabled = true
                    if homeKit.access == .allowed { done() }
                }
            },
            secondary: OnboardingAction(title: "Not now", id: "appleHomeLater", action: back)
        ) {
            VStack(spacing: Space.xs) {
                OnboardingGroup {
                    OnboardingRow(symbol: "lightbulb.2", title: "Accessories and scenes", detail: "From the Home app, beside the rest")
                    OnboardingRow(symbol: "lock", title: "Stays on this \(device)", detail: "Nothing is sent to your Hearth")
                }
                if refused, homeKit.access == .restricted {
                    OnboardingNote("Screen Time or a profile on this device keeps apps out of Apple Home.")
                }
            }
            .animation(Motion.fade, value: refused)
        }
        .onChange(of: homeKit.access) { _, access in if asked, access == .allowed { done() } }
    }
}
