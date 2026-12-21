import SwiftUI

/// Ties the running app to its notifications: their actions send through the live store, and open a device's controls,
/// to be held or given the PIN, or a camera full screen.
struct ExtensionBridge: ViewModifier {
    let store: HomeStore
    @State private var route = NotificationRoute.shared

    func body(content: Content) -> some View {
        content
            .task(id: ObjectIdentifier(store)) {
                HomeService.store = store
                HomeKitDevices.shared.attach(store)
                await Push.register()
            }
            .task(id: ObjectIdentifier(store)) { await HomeAlerts(store: store).watch() }
            .onChange(of: route.camera) { _, camera in if camera != nil { route.device = nil } }
            .sheet(isPresented: Binding { route.device != nil } set: { if !$0 { route.device = nil } }) {
                if let id = route.device { TileSheet(deviceId: id).environment(store) }
            }
            .fullScreenCover(isPresented: Binding { route.camera != nil } set: { if !$0 { route.camera = nil } }) {
                if let id = route.camera, let snapshot = store.snapshot, let source = CameraSource(notifying: id, in: snapshot) {
                    NotifiedCamera(feed: CameraFeed(source: source, backend: store.backend))
                } else {
                    ContentUnavailableView("This camera is no longer connected", systemImage: "video.slash")
                }
            }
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
