import SwiftUI

/// The forecast in full, with the city and units the tile uses.
struct WeatherSheet: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @State private var forecast: Forecast?
    @State private var error: String?
    @State private var choosing = false

    private var units: String? { tile.options.units }

    var body: some View {
        VStack(spacing: 20) {
            if let place = tile.options.place, !choosing {
                HStack {
                    Button { choosing = true } label: { Label(place.name, systemImage: "mappin.and.ellipse") }
                        .buttonStyle(.glass)
                    Spacer()
                    Picker("Units", selection: Binding(get: { units ?? "C" }, set: { value in Task { try? await store.saveOptions(tile.id) { $0.units = value } } })) {
                        Text("°C").tag("C")
                        Text("°F").tag("F")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }
                if let forecast {
                    now(forecast)
                    hours(forecast)
                    week(forecast)
                } else if let error {
                    Text(error).foregroundStyle(.secondary)
                } else {
                    ProgressView().padding(40)
                }
            } else {
                PlacePicker { place in
                    choosing = false
                    Task { try? await store.saveOptions(tile.id) { $0.place = place } }
                }
            }
        }
        .padding(.top, 8)
        .task(id: tile.options.place) { await load() }
    }

    private func now(_ forecast: Forecast) -> some View {
        VStack(spacing: 6) {
            Image(systemName: Sky.symbol(forecast.current.code, day: forecast.current.day))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 64))
                .frame(height: 80)
            Text(Degrees.format(forecast.current.temperature, units)).font(.system(size: 64, weight: .medium, design: .rounded)).monospacedDigit()
            Text(Sky.words(forecast.current.code, day: forecast.current.day)).font(.title3).foregroundStyle(.secondary)
            HStack(spacing: 18) {
                Label("Feels \(Degrees.format(forecast.current.feelsLike, units))", systemImage: "thermometer.medium")
                Label("\(Int(forecast.current.humidity))%", systemImage: "humidity")
                Label("\(Int(forecast.current.wind.rounded())) km/h", systemImage: "wind")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
        }
    }

    private func hours(_ forecast: Forecast) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(Array(forecast.hourly.enumerated()), id: \.element.time) { index, hour in
                    VStack(spacing: 8) {
                        Text(index == 0 ? "Now" : LocalDay.wall(hour.time)?.formatted(.dateTime.hour()) ?? "").font(.caption).foregroundStyle(.secondary)
                        Image(systemName: Sky.symbol(hour.code)).symbolRenderingMode(.multicolor).font(.title3).frame(height: 24)
                        Text(Degrees.format(hour.temperature, units)).font(.subheadline.weight(.medium)).monospacedDigit()
                    }
                }
            }
            .padding(16)
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private func week(_ forecast: Forecast) -> some View {
        let low = forecast.daily.map(\.low).min() ?? 0, high = forecast.daily.map(\.high).max() ?? 1
        return VStack(spacing: 0) {
            ForEach(Array(forecast.daily.enumerated()), id: \.element.date) { index, day in
                HStack(spacing: 12) {
                    Text(index == 0 ? "Today" : LocalDay.date(day.date)?.formatted(.dateTime.weekday(.wide)) ?? "").frame(width: 96, alignment: .leading)
                    Image(systemName: Sky.symbol(day.code)).symbolRenderingMode(.multicolor).frame(width: 28)
                    Text(day.rain.map { $0 >= 20 ? "\(Int($0))%" : "" } ?? "").font(.caption).foregroundStyle(Color.cool).frame(width: 34, alignment: .leading)
                    Text(Degrees.format(day.low, units)).foregroundStyle(.secondary).monospacedDigit().frame(width: 38, alignment: .trailing)
                    RangeBar(low: (day.low - low) / max(1, high - low), high: (day.high - low) / max(1, high - low))
                    Text(Degrees.format(day.high, units)).monospacedDigit().frame(width: 38, alignment: .trailing)
                }
                .font(.body)
                .padding(.vertical, 10)
                if index < forecast.daily.count - 1 { Divider() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private func load() async {
        guard let place = tile.options.place else { return }
        do {
            forecast = try await store.fetch("/api/weather?lat=\(place.latitude)&lon=\(place.longitude)") { _ in DemoHome.forecast(place) }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct RangeBar: View {
    var low: Double
    var high: Double

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(Color.primary.opacity(0.1))
                .overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [.cool, .warm], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(8, proxy.size.width * (high - low)))
                        .offset(x: proxy.size.width * low)
                }
        }
        .frame(height: 5)
    }
}

/// City search from Open-Meteo's geocoder, through the server.
struct PlacePicker: View {
    let choose: (WeatherPlace) -> Void
    @Environment(HomeStore.self) private var store
    @State private var query = ""
    @State private var places: [PlaceChoice] = []
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a city").font(.headline.weight(.medium))
            TextField("City", text: $query)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
            ForEach(places) { place in
                Button {
                    Haptics.tap()
                    choose(WeatherPlace(name: place.name, latitude: place.latitude, longitude: place.longitude))
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).font(.body.weight(.medium))
                        Text(place.region).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespaces)
            guard text.count >= 2 else { places = []; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            do {
                let encoded = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text
                places = try await store.fetch("/api/weather/places?q=\(encoded)", demo: { _ in DemoHome.places(text) }).places
                error = places.isEmpty ? "No cities match that." : nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
