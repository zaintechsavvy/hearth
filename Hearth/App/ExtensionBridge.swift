import AppIntents
import CoreSpotlight
import SwiftUI

/// Ties the running app to its intents, Spotlight and notifications: intents act through the live store, and a command
/// that opens the home opens that device's controls to be held or given the PIN.
struct ExtensionBridge: ViewModifier {
    let store: HomeStore
    @Environment(\.scenePhase) private var phase
    @State private var inbox = IntentInbox.shared
    @State private var indexed: [String] = []

    func body(content: Content) -> some View {
        content
            .task(id: ObjectIdentifier(store)) {
                HomeService.store = store
                HomeKitDevices.shared.attach(store)
                collect()
                await Push.register()
            }
            .task(id: ObjectIdentifier(store)) { await HomeAlerts(store: store).watch() }
            .onChange(of: phase) { _, phase in if phase == .active { collect() } }
            .onChange(of: inbox.camera) { _, camera in if camera != nil { inbox.pending = nil } }
            .task(id: store.snapshot) {
                guard let snapshot = store.snapshot else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                await index(snapshot)
            }
            .sheet(item: $inbox.pending) { pending in
                TileSheet(deviceId: pending.deviceId).environment(store)
            }
            .fullScreenCover(isPresented: Binding { inbox.camera != nil } set: { if !$0 { inbox.camera = nil } }) {
                if let id = inbox.camera, let snapshot = store.snapshot, let source = CameraSource(notifying: id, in: snapshot) {
                    NotifiedCamera(feed: CameraFeed(source: source, backend: store.backend))
                } else {
                    ContentUnavailableView("This camera is no longer connected", systemImage: "video.slash")
                }
            }
    }

    /// Replays what an intent sent to the demo home before the app's store was running.
    private func collect() {
        let commands = AppGroup.takeDemoCommands()
        guard store.isDemo, !commands.isEmpty else { return }
        Task {
            for pending in commands {
                if let device = store.snapshot?.device(pending.deviceId) { try? await store.send(device, pending.command) }
            }
        }
    }

    /// Lists the home's devices in Spotlight, again only when the set of devices changes.
    private func index(_ snapshot: HomeSnapshot) async {
        let items = snapshot.devices.filter { DeviceItem.Filter.any.matches($0) }.map(DeviceItem.init)
        let names = items.map { "\($0.id)|\($0.name)|\($0.room ?? "")" }
        guard names != indexed else { return }
        indexed = names
        try? await CSSearchableIndex.default().deleteAppEntities(ofType: DeviceItem.self)
        try? await CSSearchableIndex.default().indexAppEntities(items)
        HearthShortcuts.updateAppShortcutParameters()
    }
}

private struct NotifiedCamera: View {
    @State var feed: CameraFeed

    var body: some View {
        CameraFullScreen(feed: feed).task(id: feed.attempt) { await feed.run() }
    }
}

extension View {
    func extensionBridge(_ store: HomeStore) -> some View { modifier(ExtensionBridge(store: store)) }
}
