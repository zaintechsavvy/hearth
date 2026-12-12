import SwiftUI

/// Devices that are offline and batteries running low, each opening its device when tapped.
struct HealthTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store

    var body: some View {
        let issues = DeviceHealth.issues(store.snapshot?.devices ?? [])
        Group {
            if issues.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle").font(.title3).foregroundStyle(.green)
                    Text("All devices OK").font(.subheadline.weight(.medium))
                    if tile.size.columns < 4 { Text("Nothing offline, no batteries running low.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Device health").font(.subheadline.weight(.medium))
                        Spacer()
                        Text(issues.count == 1 ? "1 needs a look" : "\(issues.count) need a look").font(.footnote).foregroundStyle(.secondary)
                    }
                    HealthList(issues: Array(issues.prefix(12)), columns: tile.size.columns >= 4 ? 2 : 1)
                    Spacer(minLength: 0)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            }
        }
        .tileSurface(.rest)
    }
}

/// Every device that needs a look, for the tile opened large.
struct HealthControls: View {
    @Environment(HomeStore.self) private var store

    var body: some View {
        let issues = DeviceHealth.issues(store.snapshot?.devices ?? [])
        if issues.isEmpty {
            ContentUnavailableView("All devices OK", systemImage: "checkmark.circle", description: Text("Nothing offline, no batteries running low."))
        } else {
            HealthList(issues: issues, columns: 1).padding(.top, 8)
        }
    }
}

private struct HealthList: View {
    let issues: [DeviceHealth.Issue]
    let columns: Int
    @Environment(HomeStore.self) private var store
    @State private var opened: Device?

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .leading), count: columns), alignment: .leading, spacing: 10) {
            ForEach(issues) { issue in
                Button { opened = issue.device } label: { row(issue) }
                    .buttonStyle(PressStyle())
            }
        }
        .sheet(item: $opened) { TileSheet(deviceId: $0.id).environment(store) }
    }

    private func row(_ issue: DeviceHealth.Issue) -> some View {
        HStack(spacing: 10) {
            Image(systemName: { if case .battery = issue.problem { "battery.25percent" } else { "wifi.slash" } }())
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.orange)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.orange.opacity(0.15)))
            VStack(alignment: .leading, spacing: 0) {
                Text(issue.device.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                Text([DeviceHealth.detail(issue), issue.device.room].compactMap(\.self).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}
