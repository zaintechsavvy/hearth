import Foundation

/// The demo home's assistant: no model, only "turn on" and "turn off" for the devices it can name, so the sheet can be tried offline.
@MainActor
enum DemoAssistant {
    static func reply(to text: String, in store: HomeStore) async -> AssistantReply {
        let words = Search.terms(text)
        let on = words.contains("on") || words.contains("open")
        let off = words.contains("off") || words.contains("close")
        let switchable = (store.snapshot?.devices ?? []).filter { ["light", "switch", "fan"].contains($0.kind) }
        let named = switchable.filter { device in words.contains { Search.terms(device.name).contains($0) || Search.terms(device.room ?? "").contains($0) } }
        let devices = named.isEmpty && words.contains(where: { $0.hasPrefix("light") }) ? switchable.filter { $0.kind == "light" } : named
        guard on != off, !devices.isEmpty else {
            return AssistantReply(reply: "In the demo home I can turn lights, switches, and fans on or off, and play or pause the music. Try \u{201C}turn off the kitchen lights\u{201D}.", actions: [])
        }
        var actions: [AssistantReply.Action] = []
        for device in devices {
            let ok = (try? await store.send(device, .power(on))) != nil
            actions.append(.init(deviceId: device.id, name: device.name, summary: ok ? (on ? "On" : "Off") : "Failed", ok: ok))
        }
        return AssistantReply(reply: "Done. I turned \(on ? "on" : "off") \(ListFormatter.localizedString(byJoining: devices.map(\.name))).", actions: actions)
    }
}
