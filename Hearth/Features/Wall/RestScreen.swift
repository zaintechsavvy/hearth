import SwiftUI
import UIKit

/// The resting screen: the chosen clock face, the photo frame with the time over it, or a near-black screen. The clock
/// drifts a few points each minute so nothing burns into the panel.
struct RestScreen: View {
    let settings: WallSettings
    let night: Bool
    let shown: Bool
    @Environment(HomeStore.self) private var store
    @State private var frameEmpty = false
    @State private var weather: String?
    /// How far the clock wanders from the middle, in points; the face is drawn this much larger so its edges never show.
    private static let drift: CGFloat = 10

    var body: some View {
        let red = night && settings.nightRed
        let photos = settings.showsPhotos(night: night) && !settings.darkRest
        ZStack {
            if settings.darkRest {
                OKLCH(0.03, 0, 0).color
            } else {
                RadialGradient(colors: [OKLCH(0.22, 0.01, 260).color, OKLCH(0.08, 0.005, 260).color], center: .top, startRadius: 0, endRadius: 1400)
                Color.black.opacity(night ? 1 : 0)
                if photos { PhotoRest(settings: settings, night: night, shown: shown, empty: $frameEmpty) }
                GeometryReader { proxy in
                    TimelineView(.everyMinute) { context in
                        let minute = context.date.timeIntervalSince1970 / 60
                        RestFace(settings: settings, night: night, sun: store.snapshot?.sun, photos: photos && !frameEmpty, size: proxy.size, weather: weather)
                            .padding(-Self.drift)
                            .offset(x: sin(minute * 0.7) * Self.drift, y: cos(minute * 0.53) * Self.drift * 0.8)
                            .animation(.easeInOut(duration: 6), value: Int(minute))
                    }
                }
                .opacity(photos && !frameEmpty ? 1 : settings.restBrightness(night: night))
                Text("Touch to wake")
                    .font(.caption)
                    .foregroundStyle(red ? WallPalette.nightRed : .white)
                    .opacity(max(0.12, settings.restBrightness(night: night) * 0.4))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 24)
            }
            if shown, let player = Speakers.players(store.snapshot?.devices ?? []).first(where: { $0.playing && $0.title != nil }) {
                RestNowPlaying(player: player)
                    .opacity(max(0.3, settings.restBrightness(night: night)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: phone ? .topLeading : .bottomLeading)
                    .padding(.horizontal, 24)
                    .padding(.vertical, phone ? 64 : 24)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .task(id: weatherTile?.options.place) { await loadWeather() }
        .animation(WallMotion.night, value: night)
        .accessibilityElement(children: shown ? .contain : .ignore)
        .accessibilityLabel(shown ? "Wake the screen" : "")
        .accessibilityAddTraits(shown ? .isButton : [])
        .accessibilityHidden(!shown)
    }

    /// A phone's footer lines run the width of the screen, so what plays moves to the top corner there.
    private var phone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// The first weather tile with a place, whose reading sits under the digital clock as on the web.
    private var weatherTile: Tile? {
        guard let snapshot = store.snapshot else { return nil }
        return snapshot.pages.lazy.flatMap { DashboardLayout.resolve($0.layout, devices: snapshot.devices) }.first { $0.kind == "weather" && $0.options.place != nil }
    }

    private func loadWeather() async {
        guard let tile = weatherTile, let place = tile.options.place else { weather = nil; return }
        while !Task.isCancelled {
            if let forecast = try? await store.fetch("/api/weather?lat=\(place.latitude)&lon=\(place.longitude)", demo: { _ in DemoHome.forecast(place) }) {
                weather = "\(Degrees.format(forecast.current.temperature, tile.options.units)) · \(Sky.words(forecast.current.code, day: forecast.current.day))"
            }
            try? await Task.sleep(for: .seconds(600))
        }
    }
}

/// What plays now, small in the corner, so music left on is easy to notice from across the room.
private struct RestNowPlaying: View {
    let player: Player
    @State private var bouncing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule().frame(width: 2.5, height: 12)
                        .scaleEffect(y: bouncing ? 1 : 0.3, anchor: .bottom)
                        .animation(.easeInOut(duration: 1.1).repeatForever().delay(Double(index) * 0.35), value: bouncing)
                }
            }
            .frame(height: 12)
            ArtworkView(address: player.artwork, radius: 8).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(player.title ?? "").font(.subheadline)
                if let artist = player.artist { Text(artist).font(.caption).opacity(0.65) }
            }
            .lineLimit(1)
        }
        .foregroundStyle(Color.white.opacity(0.78))
        .padding(.vertical, 6)
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .frame(maxWidth: 340, alignment: .leading)
        .background(Capsule().fill(Color.white.opacity(0.07)).strokeBorder(Color.white.opacity(0.08)))
        .fixedSize(horizontal: true, vertical: false)
        .onAppear { bouncing = !reduceMotion }
        .accessibilityLabel("Now playing \(player.title ?? "")")
    }
}

/// The chosen face, sized to the screen; digital and the photo frame get the date over large digits.
struct RestFace: View {
    let settings: WallSettings
    let night: Bool
    let sun: SunTimes?
    var photos = false
    let size: CGSize
    var weather: String?

    var body: some View {
        if photos || settings.clockFace == .digital {
            DigitalGlance(settings: settings, night: night, size: size, frame: photos ? settings.frameClock : nil, weather: weather)
        } else {
            switch settings.clockFace {
            case .analog: AnalogFace(settings: settings, night: night)
            case .luxury: LuxuryFace(settings: settings, night: night)
            case .words: WordFace(settings: settings, night: night)
            case .daylight, .digital: DaylightFace(settings: settings, night: night, sun: sun)
            }
        }
    }
}

/// The digital resting screen: the date over large digits, centred, or lower left and a size down over photos.
struct DigitalGlance: View {
    let settings: WallSettings
    let night: Bool
    let size: CGSize
    var frame: WallSettings.FrameClock?
    var weather: String?

    var body: some View {
        let red = night && settings.nightRed
        let ink = red ? WallPalette.nightRed : frame != nil ? .white : WallPalette.pick(WallPalette.clock, settings).color
        let corner = frame == .corner
        WallTimeline { date in
            VStack(alignment: corner ? .leading : .center, spacing: ClockWords.clamp(4, size.height * 0.01, 12)) {
                Text(ClockWords.date(date))
                    .font(.system(size: ClockWords.clamp(18, size.width * 0.026, 32), weight: .medium))
                    .foregroundStyle(red ? WallPalette.nightRedDim : ink.opacity(0.62))
                DigitalTime(date: date, size: size, layout: frame == nil ? settings.digitLayout : .inline, scale: settings.digitScale,
                            sizeOverride: frame == nil ? nil : ClockWords.clamp(64, size.width * 0.11, 168))
                    .foregroundStyle(ink)
                if let weather {
                    Label(weather, systemImage: "thermometer.medium")
                        .font(.system(size: ClockWords.clamp(18, size.width * 0.022, 26)))
                        .foregroundStyle(ink.opacity(0.8))
                        .padding(.top, ClockWords.clamp(8, size.height * 0.016, 22))
                }
            }
            .shadow(color: frame == nil ? .clear : .black.opacity(0.5), radius: 14, y: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: frame == nil ? .center : corner ? .bottomLeading : .bottom)
            .padding(.leading, corner ? max(size.width * 0.05, 24) : 0)
            .padding(.bottom, frame == nil ? 0 : max(size.height * 0.08, 40))
            .accessibilityElement(children: .combine)
        }
    }
}
