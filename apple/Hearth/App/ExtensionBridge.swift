import AppIntents
import CoreSpotlight
import SwiftUI
import WidgetKit

/// Ties the running app to its intents, Spotlight and extensions: intents act through the live store, commands that
/// need confirming open the confirm sheet, and each change to the home is shared with the widgets.
struct ExtensionBridge: ViewModifier {
    let store: HomeStore
    @Environment(\.scenePhase) private var phase
    @State private var inbox = IntentInbox.shared
    @State private var indexed: [String] = []
    @State private var activities = LiveActivityCenter()

    func body(content: Content) -> some View {
        content
            .task(id: ObjectIdentifier(store)) {
                HomeService.store = store
                collect()
                await Push.register()
                #if DEBUG
                for sample in UserDefaults.standard.string(forKey: "activity")?.split(separator: ",") ?? [] { activities.sample(String(sample)) }
                #endif
            }
            .onChange(of: phase) { _, phase in if phase == .active { collect() } }
            .onChange(of: store.snapshot, initial: true) { _, snapshot in if let snapshot { activities.update(snapshot) } }
            .task(id: store.snapshot) {
                guard let snapshot = store.snapshot else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                AppGroup.cache(snapshot)
                ControlCenter.shared.reloadAllControls()
                WidgetCenter.shared.reloadAllTimelines()
                await index(snapshot)
            }
            .sheet(item: $inbox.pending) { pending in
                if let device = store.snapshot?.device(pending.deviceId) {
                    ConfirmSheet(device: device, command: pending.command, openMethod: store.snapshot?.openMethod ?? "hold")
                        .environment(store)
                }
            }
            #if DEBUG
            .fullScreenCover(isPresented: .constant(["widgets", "activity"].contains(UserDefaults.standard.string(forKey: "gallery")))) {
                if UserDefaults.standard.string(forKey: "gallery") == "activity" { ActivityGallery() } else if let snapshot = store.snapshot { WidgetGallery(snapshot: snapshot) }
            }
            #endif
    }

    /// Picks up what an extension left for the app: a command to confirm, and anything sent to the demo home.
    private func collect() {
        inbox.collect()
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

extension View {
    func extensionBridge(_ store: HomeStore) -> some View { modifier(ExtensionBridge(store: store)) }
}
