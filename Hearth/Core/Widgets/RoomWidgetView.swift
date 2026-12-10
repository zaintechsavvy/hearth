import AppIntents
import SwiftUI
import WidgetKit

/// A room at a glance: what is on and how warm it is, with All off, and on a medium widget what is on, each a tap to toggle.
struct RoomWidgetView: View {
    struct Content: Sendable {
        var room: RoomItem
        var on: [Device]
        var temperature: Double?
    }

    let entry: WidgetEntry<Content>
    let family: WidgetFamily

    var body: some View {
        Group {
            if let content = entry.content {
                if family == .systemSmall {
                    summary(content)
                } else {
                    HStack(alignment: .top, spacing: 14) {
                        summary(content).frame(maxWidth: 130)
                        list(content)
                    }
                }
            } else {
                WidgetMessage(text: entry.message ?? "Choose a room in Edit Widget.", symbol: "square.split.bottomrightquarter")
            }
        }
        .widgetSurface(glow: entry.content.map { !$0.on.isEmpty } == true ? Color.tile(nil) : nil)
    }

    private func headline(_ content: Content) -> String {
        let kinds = Set(content.on.map(\.kind))
        guard let kind = kinds.first else { return "All off" }
        let noun = kinds.count > 1 ? "device" : kind == "light" ? "light" : kind == "fan" ? "fan" : "switch"
        return content.on.count == 1 ? "1 \(noun) on" : "\(content.on.count) \(noun == "switch" ? "switches" : noun + "s") on"
    }

    private func summary(_ content: Content) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(content.room.name).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Text(headline(content)).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText()).invalidatableContent()
            if let temperature = content.temperature {
                Label("\(Temperature.format(temperature))°", systemImage: "thermometer.medium").font(.subheadline).foregroundStyle(.secondary).contentTransition(.numericText())
            }
            Spacer(minLength: 8)
            Button(intent: RoomOffIntent(room: content.room)) {
                Label("All off", systemImage: "power")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Capsule().fill(Color.primary.opacity(0.09)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(content.on.isEmpty)
            .opacity(content.on.isEmpty ? 0.45 : 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.smooth(duration: 0.4), value: content.on.count)
    }

    private func list(_ content: Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if content.on.isEmpty {
                Spacer()
                Text("Everything in \(content.room.name) is off.").font(.footnote).foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(content.on.prefix(4), id: \.id) { device in
                    Button(intent: DeviceActionIntent(device: DeviceItem(device), action: .toggle)) {
                        HStack(spacing: 8) {
                            Image(systemName: TileIcons.symbol(TileIcons.defaultStyle(device).icon)).symbolVariant(.fill).font(.footnote).frame(width: 18).foregroundStyle(Color.tile(TileIcons.defaultStyle(device).color)).widgetAccentable()
                            Text(device.name).font(.footnote.weight(.medium)).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(device.state.text).font(.caption).foregroundStyle(.secondary).contentTransition(.numericText())
                        }
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
                if content.on.count > 4 { Text("and \(content.on.count - 4) more").font(.caption).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.smooth(duration: 0.4), value: content.on.map(\.id))
    }
}
