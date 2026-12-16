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
        OnboardingPage(back: back) {
            OnboardingCard(title: "Bring your home in", detail: anything ? "Hearth already shows what these connect." : "Connect what runs your home. You can add more in Settings.") {
                VStack(spacing: Space.xs) {
                    ForEach(integrations, id: \.id) { integration in
                        HomeRow(symbol: Connection.symbol(integration.kind ?? ""), title: integration.name, detail: Self.status(integration))
                    }
                    if integrations.isEmpty {
                        Button { Haptics.tap(); connecting = true } label: {
                            HomeRow(symbol: "house", title: "Connect Home Assistant", detail: "Or a Matter server, on your Hearth", action: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("setupConnections")
                    }
                    appleHomeRow
                }
                VStack(spacing: Space.xxs) {
                    if anything {
                        Button { Haptics.tap(); done() } label: { Text("Continue").onboardingButton() }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("homeContinue")
                    }
                    OnboardingLater(action: done)
                }
            }
            .animation(Motion.reduced(Motion.spring), value: integrations.map(\.id))
            .animation(Motion.fade, value: homeKit.access)
        }
        .connectionsSheet($connecting)
    }

    @ViewBuilder private var appleHomeRow: some View {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        if homeKit.enabled, homeKit.access == .allowed {
            HomeRow(symbol: "homekit", title: "Apple Home", detail: "\(homeKit.devices.count) \(homeKit.devices.count == 1 ? "accessory" : "accessories") on this \(device)")
        } else if homeKit.enabled, [.denied, .restricted].contains(homeKit.access) {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                HomeRow(symbol: "homekit", title: "Apple Home", detail: "Turn on in Settings", action: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("setupAppleHome")
        } else {
            Button { Haptics.tap(); appleHome() } label: {
                HomeRow(symbol: "homekit", title: "Add Apple Home from this \(device)", detail: "Accessories in the Home app", action: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("setupAppleHome")
        }
    }

    private static func status(_ integration: IntegrationStatus) -> String {
        guard integration.ok else { return integration.error ?? "Not answering" }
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

/// One source of devices on the step's card: its symbol, name and state, with a chevron when tapping it does something.
private struct HomeRow: View {
    let symbol: String
    let title: String
    let detail: String
    var action = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.inside(Radius.large, padding: Space.l), style: .continuous)
        HStack(spacing: Space.s) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(.primary.opacity(0.06)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: action ? "chevron.right" : "checkmark")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(action ? .tertiary : .secondary)
        }
        .padding(Space.s)
        .background(shape.fill(scheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.55)))
        .contentShape(shape)
        .accessibilityElement(children: .combine)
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
        OnboardingPage(back: back) {
            OnboardingCard(title: "Apple Home", detail: "Hearth shows your Apple Home accessories on this device only. Nothing leaves it.", symbol: "homekit") {
                if refused {
                    Text(homeKit.access == .restricted ? "Screen Time or a profile on this device keeps apps out of Apple Home." : "Hearth isn't allowed to use Apple Home yet.")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
                Button {
                    Haptics.tap()
                    if refused {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } else {
                        asked = true
                        homeKit.enabled = true
                        if homeKit.access == .allowed { done() }
                    }
                } label: {
                    Text(refused ? "Turn on in Settings" : "Continue").contentTransition(.opacity).onboardingButton()
                }
                .buttonStyle(.plain)
                .disabled(asked && homeKit.access == .asking)
                .accessibilityIdentifier("appleHomeContinue")
            }
            .animation(Motion.fade, value: refused)
        }
        .onChange(of: homeKit.access) { _, access in if asked, access == .allowed { done() } }
    }
}
