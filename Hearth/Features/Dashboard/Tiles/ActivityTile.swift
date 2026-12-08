import SwiftUI

/// The latest changes at home, read again whenever the home changes. A tap opens Activity.
struct ActivityTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.showActivity) private var showActivity
    @State private var entries: [ActivityEntry]?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Activity").font(.subheadline.weight(.medium))
                Spacer()
                Text("See all").font(.caption).foregroundStyle(.secondary)
            }
            if let error {
                Text(error).font(.footnote).foregroundStyle(.secondary)
            } else if let entries, entries.isEmpty {
                Text("Nothing yet today.").font(.footnote).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(entries ?? []) { entry in
                        ActivityRow(entry: entry, device: store.snapshot?.device(entry.deviceId), compact: true)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(Tiles.spring, value: entries)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .tileSurface(.rest)
        .tileGesture(onTap: { showActivity(()) }, onHold: nil)
        .task(id: store.changes) {
            do {
                let page = try await store.activity()
                entries = Array(page.entries.prefix(tile.size.rows * 3))
                error = nil
            } catch {
                if entries == nil { self.error = "The activity log is unavailable." }
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var showActivity = EnvironmentAction<Void> { _ in }
}
