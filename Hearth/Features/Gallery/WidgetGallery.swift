#if DEBUG
import SwiftUI
import WidgetKit

/// The Hearth widget drawn at its iPhone sizes from the live home, for screenshots: launch with `-gallery widgets`.
struct WidgetGallery: View {
    let snapshot: HomeSnapshot

    private func first(_ filter: DeviceItem.Filter) -> WidgetTile? {
        snapshot.devices.first { $0.available && filter.matches($0) }.flatMap { WidgetTile($0) }
    }

    var body: some View {
        let picks = [first(.lock), first(.garage), first(.thermostat), first(.power)].compactMap(\.self)
        ScrollView {
            VStack(spacing: 22) {
                ForEach([1, 2, 4], id: \.self) { count in
                    let tiles = Array(picks.prefix(count))
                    HStack(spacing: 22) {
                        widget(tiles, .systemSmall)
                        lockScreen(tiles, .accessoryCircular, width: 72, height: 72)
                    }
                    widget(tiles, .systemMedium)
                }
                widget(WidgetTile.tiles(snapshot, family: .systemLarge), .systemLarge)
                lockScreen(Array(picks.prefix(2)), .accessoryRectangular, width: 172, height: 76)
            }
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [Color(hex: "#5b6b8c"), Color(hex: "#c98f6b")], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func widget(_ tiles: [WidgetTile], _ family: WidgetFamily) -> some View {
        let size = family == .systemSmall ? CGSize(width: 170, height: 170) : family == .systemMedium ? CGSize(width: 364, height: 170) : CGSize(width: 364, height: 382)
        return HearthWidgetView(entry: WidgetEntry(content: tiles), family: family)
            .padding(11)
            .frame(width: size.width, height: size.height)
            .background(WidgetSurface())
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }

    private func lockScreen(_ tiles: [WidgetTile], _ family: WidgetFamily, width: CGFloat, height: CGFloat) -> some View {
        HearthWidgetView(entry: WidgetEntry(content: tiles), family: family)
            .frame(width: width, height: height).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
}
#endif
