import Foundation

/// The demo home's settings, kept on the device until the demo home is left.
@MainActor
final class DemoSettings {
    private(set) static var shared = DemoSettings()

    static func reset() { shared = DemoSettings() }

    var settings = HomeSettings(
        role: "owner", ownerName: "Alex",
        integrations: [.init(id: "demo", name: "Demo home", kind: "demo", address: nil)],
        cameras: [.init(id: "porch", name: "Porch", host: "192.168.1.20:554")],
        relayUrl: "", homeAssistants: [],
        calendars: [.init(id: "family", name: "Family", color: "rose", host: "calendar.google.com")],
        members: [.init(id: "sam", name: "Sam", email: "sam@example.com", role: "member", pages: nil)],
        invites: [],
        pages: [.init(id: "home", name: "Home"), .init(id: "night", name: "Night")],
        security: .init(method: "hold", hasPin: false),
        alerts: .init(doorbell: true, safety: true, locks: true, timers: true, medications: true, openMinutes: 10),
        shareBackground: false,
        spotify: .init(clientId: "", fromEnv: false, account: nil, linked: false, redirectUri: "https://hearth.example.com/api/spotify/callback")
    )
}
