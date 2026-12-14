import SwiftUI

/// The time and date in the viewer's own locale.
struct ClockTile: View {
    let tile: Tile
    @Environment(\.openTile) private var open

    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 4) {
                Text(time(context.date))
                    .font(.system(size: tile.size.rows == 1 ? 30 : 52))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(tile.size.columns == 1 ? .caption : .subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(tile.size.rows == 1 ? 18 : 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: tile.size.rows == 1 ? .leading : .bottomLeading)
        }
        .tileSurface(.rest)
        .tileGesture(onTap: { open(tile.id) }, onHold: nil)
        .accessibilityElement(children: .combine)
    }

    /// The system's short time with its digits drawn tight, leaving the space before AM or PM at its own width.
    private func time(_ date: Date) -> AttributedString {
        var time = date.formatted(.dateTime.hour().minute().attributedStyle)
        for (field, range) in time.runs[\.dateField] where field == .hour || field == .minute { time[range].tracking = tile.size.rows == 1 ? -0.9 : -1.6 }
        return time
    }
}

/// A large clock with seconds, and the day's sunrise and sunset when the home has a location.
struct ClockSheet: View {
    @Environment(HomeStore.self) private var store

    var body: some View {
        VStack(spacing: 24) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 6) {
                    Text(context.date.formatted(.dateTime.hour().minute().second()))
                        .font(.system(size: 64))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day().year())).font(.title3).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 24)
            if let sun = store.snapshot?.sun, let rise = ISO8601.parse(sun.sunrise), let set = ISO8601.parse(sun.sunset) {
                HStack(spacing: 12) {
                    moment("Sunrise", "sunrise.fill", rise)
                    moment("Sunset", "sunset.fill", set)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func moment(_ title: String, _ symbol: String, _ date: Date) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.title2)
            Text(date.formatted(date: .omitted, time: .shortened)).font(.headline.weight(.medium)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
