import SwiftUI

/// The resting screen: the chosen clock face, the photo frame with the time over it, or a near-black screen. The clock
/// drifts a few points each minute so nothing burns into the panel.
struct RestScreen: View {
    let settings: WallSettings
    let night: Bool
    @Environment(HomeStore.self) private var store
    @State private var frameEmpty = false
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
                if photos { PhotoRest(settings: settings, night: night, empty: $frameEmpty) }
                GeometryReader { proxy in
                    TimelineView(.everyMinute) { context in
                        let minute = context.date.timeIntervalSince1970 / 60
                        RestFace(settings: settings, night: night, sun: store.snapshot?.sun, photos: photos && !frameEmpty, size: proxy.size)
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
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 1.5), value: night)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Wake the screen")
        .accessibilityAddTraits(.isButton)
    }
}

/// The chosen face, sized to the screen; digital and the photo frame get the date over large digits.
struct RestFace: View {
    let settings: WallSettings
    let night: Bool
    let sun: SunTimes?
    var photos = false
    let size: CGSize

    var body: some View {
        if photos || settings.clockFace == .digital {
            DigitalGlance(settings: settings, night: night, size: size, frame: photos ? settings.frameClock : nil)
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
            }
            .shadow(color: frame == nil ? .clear : .black.opacity(0.5), radius: 14, y: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: frame == nil ? .center : corner ? .bottomLeading : .bottom)
            .padding(.leading, corner ? max(size.width * 0.05, 24) : 0)
            .padding(.bottom, frame == nil ? 0 : max(size.height * 0.08, 40))
            .accessibilityElement(children: .combine)
        }
    }
}
