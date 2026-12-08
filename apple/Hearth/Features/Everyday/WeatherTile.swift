import SwiftUI

/// Weather for a place, from Open-Meteo: now, the next hours, or the week, depending on the tile size.
struct WeatherTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var forecast: Forecast?
    @State private var error: String?

    var body: some View {
        content
            .foregroundStyle(.primary)
            .tileSurface(.rest)
            .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
            .task(id: tile.options.place) { await load() }
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var content: some View {
        if let place = tile.options.place {
            if let forecast {
                loaded(forecast, place)
            } else if let error {
                Text(error).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            } else {
                ProgressView()
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse").font(.title3)
                Text("Choose a city").font(.subheadline.weight(.medium))
            }
            .foregroundStyle(.secondary)
        }
    }

    private func loaded(_ forecast: Forecast, _ place: WeatherPlace) -> some View {
        let units = tile.options.units
        let today = forecast.daily.first
        return VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    reading(forecast, units)
                    Spacer(minLength: 4)
                    whereText(place, today, units, alignment: .trailing)
                }
                VStack(alignment: .leading, spacing: 4) {
                    reading(forecast, units)
                    whereText(place, today, units, alignment: .leading)
                }
            }
            if tile.size == TileSize(2, 2) {
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    hours(forecast, units, 5)
                    hours(forecast, units, 4)
                }
            } else if tile.size == TileSize(4, 2) {
                Spacer(minLength: 0)
                HStack {
                    ForEach(Array(forecast.daily.enumerated()), id: \.element.date) { index, day in
                        VStack(spacing: 6) {
                            Text(index == 0 ? "Today" : LocalDay.date(day.date)?.formatted(.dateTime.weekday(.abbreviated)) ?? "").font(.caption).foregroundStyle(.secondary)
                            Image(systemName: Sky.symbol(day.code)).symbolRenderingMode(.multicolor).font(.system(size: 20))
                            Text(Degrees.format(day.high, units)).font(.subheadline.weight(.medium)).monospacedDigit()
                            Text(Degrees.format(day.low, units)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, tile.size.rows == 1 ? 8 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: tile.size.rows == 1 ? .leading : .topLeading)
    }

    private func reading(_ forecast: Forecast, _ units: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: Sky.symbol(forecast.current.code, day: forecast.current.day))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: tile.size.rows == 1 ? 28 : 34))
            VStack(alignment: .leading, spacing: 0) {
                Text(Degrees.format(forecast.current.temperature, units))
                    .font(.system(size: tile.size == TileSize(4, 2) ? 44 : tile.size.rows == 1 ? 26 : 32, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                Text(Sky.words(forecast.current.code, day: forecast.current.day)).font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize()
            }
        }
        .fixedSize()
    }

    private func whereText(_ place: WeatherPlace, _ today: Forecast.Day?, _ units: String?, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(place.name).font(.subheadline.weight(.medium)).lineLimit(1).fixedSize()
            if let today { Text("H \(Degrees.format(today.high, units)) · L \(Degrees.format(today.low, units))").font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).fixedSize() }
        }
    }

    private func hours(_ forecast: Forecast, _ units: String?, _ count: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(forecast.hourly.dropFirst().prefix(count), id: \.time) { hour in
                VStack(spacing: 6) {
                    Text(LocalDay.wall(hour.time)?.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated))) ?? "").font(.caption2).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                    Image(systemName: Sky.symbol(hour.code)).symbolRenderingMode(.multicolor).font(.system(size: 17))
                    Text(Degrees.format(hour.temperature, units)).font(.footnote.weight(.medium)).monospacedDigit().lineLimit(1).fixedSize()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func load() async {
        guard let place = tile.options.place else { return }
        while !Task.isCancelled {
            do {
                forecast = try await store.fetch("/api/weather?lat=\(place.latitude)&lon=\(place.longitude)") { _ in DemoHome.forecast(place) }
                error = nil
            } catch {
                if forecast == nil { self.error = error.localizedDescription }
            }
            try? await Task.sleep(for: .seconds(600))
        }
    }
}

enum Degrees {
    static func format(_ celsius: Double, _ units: String?) -> String {
        "\(Int((units == "F" ? celsius * 9 / 5 + 32 : celsius).rounded()))°"
    }
}
