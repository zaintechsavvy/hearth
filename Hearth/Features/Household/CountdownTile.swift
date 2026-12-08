import SwiftUI

/// Days until one date, in big type, tinted its own colour. Yearly dates roll on to next year once they pass.
struct CountdownTile: View {
    let tile: Tile
    let item: (item: WidgetItem, data: Countdown)?

    var body: some View {
        if let countdown = item?.data {
            TimelineView(.everyMinute) { context in
                let (days, date) = countdown.days(context.date)
                let large = tile.size.rows > 1
                let tint = Color(hex: countdown.color)
                let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text(countdown.emoji).font(.system(size: large ? 34 : 26))
                    if large { Spacer(minLength: 0) }
                    VStack(alignment: .leading, spacing: 0) {
                        if days == 0 {
                            Text("Today").font(.system(size: large ? 40 : 24, weight: .semibold)).foregroundStyle(tint)
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text("\(abs(days))").font(.system(size: large ? 52 : 28, weight: .semibold)).monospacedDigit().foregroundStyle(tint).contentTransition(.numericText())
                                Text("\(abs(days) == 1 ? "day" : "days") \(days < 0 ? "ago" : "to go")").font(large ? .subheadline : .caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                            }
                        }
                        Text(countdown.title).font(large ? .headline.weight(.medium) : .subheadline.weight(.medium)).lineLimit(1)
                        Text(date.formatted(Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year) ? .dateTime.weekday(.abbreviated).month(.abbreviated).day() : .dateTime.weekday(.abbreviated).month(.abbreviated).day().year()))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(large ? 18 : 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [tint.opacity(days == 0 ? 0.3 : 0.16), tint.opacity(0.02)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .householdSurface(tile)
                .accessibilityElement(children: .combine)
            }
        } else {
            SetupTile(tile: tile, symbol: "hourglass", title: "Set up a countdown", hint: "A trip, a birthday, a big day", tone: "#8b5cf6")
        }
    }
}

struct CountdownSheet: View {
    let tile: Tile
    let item: (item: WidgetItem, data: Countdown)?
    @Environment(HomeStore.self) private var store

    private static let emoji = ["🎉", "✈️", "🎂", "🏖️", "🎄", "💍", "🎓", "👶", "🏠", "🎃", "❤️", "⚽️"]

    var body: some View {
        SingleItemForm(kind: "countdown", tile: tile, item: item?.item,
                       initial: item?.data ?? Countdown(title: "", date: Day.key(Date().addingTimeInterval(30 * 86_400)), emoji: "🎉", color: "#8b5cf6", yearly: false)) { $countdown in
            InputField(label: "What for", text: $countdown.title, prompt: "Japan trip", limit: 50)
            DayField(label: "Date", day: $countdown.date)
            EmojiChoice(value: $countdown.emoji, options: Self.emoji)
            ColorChoice(value: $countdown.color)
            Toggle("Repeats every year, like a birthday", isOn: $countdown.yearly).font(.subheadline)
        }
        if let item {
            Button(role: .destructive) {
                Task { try? await store.perform("deleteWidgetItem", .string(item.item.id)) }
            } label: { Label("Remove countdown", systemImage: "trash").frame(maxWidth: .infinity) }
                .buttonStyle(.glass).controlSize(.large)
        }
    }
}
