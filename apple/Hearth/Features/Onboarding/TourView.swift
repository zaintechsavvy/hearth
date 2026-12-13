import SwiftUI

/// A few quiet pages on how Hearth works, each one small piece of the app on a demo home of its own and a line about it.
/// Skip goes straight to the ways in.
struct TourView: View {
    let skip: () -> Void
    let done: () -> Void
    @State private var page = 0
    @State private var home: HomeStore
    @State private var music: MusicStore
    @State private var lock = ScrollLock()
    @State private var sheet: HomeSheet?
    @State private var expanded: HomeSheet?
    @State private var landscape = false
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass

    private static let pages: [(title: String, line: String)] = [
        ("Your home at a glance", "Lights and fans are tiles. Tap one to switch it, or the thermostat to set it."),
        ("Hold to unlock", "Doors and the garage open only with a press and hold, so nothing opens by accident."),
        ("Made for the wall", "On a tablet by the door, Hearth rests as a clock and wakes at a touch."),
    ]

    init(skip: @escaping () -> Void, done: @escaping () -> Void) {
        self.skip = skip
        self.done = done
        let home = HomeStore(backend: .demo(DemoHome()))
        _home = State(initialValue: home)
        _music = State(initialValue: MusicStore(home: home))
    }

    private var last: Bool { page == Self.pages.count - 1 }
    private var regular: Bool { sizeClass == .regular }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { Haptics.tap(); skip() }
                    .font(.body.weight(.medium))
                    .foregroundStyle(.secondary)
                    .opacity(last ? 0 : 1)
                    .disabled(last)
                    .accessibilityIdentifier("tourSkip")
            }
            .frame(height: regular ? 52 : 44)
            .padding(.horizontal, regular ? Space.xl : Space.l)
            TabView(selection: $page) {
                ForEach(Self.pages.indices, id: \.self) { index in
                    TourPage(index: index, title: Self.pages[index].title, line: Self.pages[index].line, shown: page == index, sideBySide: regular && landscape).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .scrollDisabled(lock.locked)
            VStack(spacing: Space.l) {
                HStack(spacing: Space.xs) {
                    ForEach(Self.pages.indices, id: \.self) { index in
                        Capsule().fill(.primary.opacity(index == page ? 0.7 : 0.18)).frame(width: index == page ? 18 : 7, height: 7)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(Self.pages.count)")
                Button {
                    if last { Haptics.tap(); done() } else { withAnimation(Motion.gentle) { page += 1 } }
                } label: {
                    Text(last ? "Get Started" : "Continue").contentTransition(.opacity).onboardingButton()
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 400)
                .accessibilityIdentifier("tourContinue")
            }
            .padding(.horizontal, Space.l)
            .padding(.bottom, regular ? Space.xl : Space.l)
            .animation(Motion.snappy, value: page)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { landscape = $0 }
        .haptic(.impact(weight: .light), trigger: page)
        .environment(home)
        .environment(music)
        .environment(\.scrollLock, lock)
        .environment(\.openTile, EnvironmentAction(open))
        .sheet(item: $sheet) { sheet in
            if case .tile(let id) = sheet { TileSheet(tileId: id, pageId: "home").environment(home) }
        }
        .fullScreenCover(item: $expanded) { expanded in
            if case .tile(let id) = expanded {
                ThermostatScreen(tileId: id, pageId: "home") { present(nil) }
                    .environment(home)
                    .environment(app)
                    .presentationBackground(.clear)
            }
        }
    }

    private func open(_ tileId: String) {
        guard let snapshot = home.snapshot else { return }
        let tile = DashboardLayout.resolve(snapshot.pages.first?.layout ?? [], devices: snapshot.devices).first { $0.id == tileId }
        if snapshot.device(tile?.link)?.kind == "thermostat" { present(.tile(tileId)) } else { sheet = .tile(tileId) }
    }

    private func present(_ next: HomeSheet?) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { expanded = next }
    }
}

private struct TourPage: View {
    let index: Int
    let title: String
    let line: String
    let shown: Bool
    let sideBySide: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let regular = sizeClass == .regular
        Group {
            if sideBySide {
                HStack(spacing: 72) {
                    art.frame(maxWidth: 560, maxHeight: 480)
                    caption(regular: true, alignment: .leading).frame(maxWidth: 380, alignment: .leading)
                }
                .frame(maxWidth: 1040)
            } else {
                VStack(spacing: regular ? Space.xxl : Space.xl) {
                    Spacer(minLength: Space.m)
                    art.frame(maxWidth: regular ? 600 : 360, maxHeight: regular ? 520 : 340)
                    caption(regular: regular, alignment: .center).frame(maxWidth: regular ? 560 : 400)
                    Spacer(minLength: Space.m)
                }
            }
        }
        .padding(.horizontal, regular ? Space.xxl : Space.xl)
    }

    private var art: some View {
        Group {
            switch index {
            case 0: TourTiles()
            case 1: TourHold()
            default: TourWall(shown: shown)
            }
        }
        .accessibilityHidden(true)
    }

    private func caption(regular: Bool, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: regular ? Space.s : Space.xs) {
            Text(title).font(regular ? .largeTitle.weight(.medium) : .title.weight(.medium)).accessibilityAddTraits(.isHeader)
            Text(line).font(regular ? .title3 : .body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(alignment == .leading ? .leading : .center)
    }
}

/// The wash every onboarding screen sits on: the chosen background, the Lake until one is chosen, blurred and veiled as Settings is.
struct OnboardingBackdrop: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Wallpaper(background: app.background, photo: app.photo, blur: Backdrop.settingsBlur)
            .overlay((scheme == .dark ? Color.black.opacity(0.22) : Color.white.opacity(0.6)).ignoresSafeArea())
            .animation(Motion.gentle, value: app.background)
            .allowsHitTesting(false)
    }
}

extension View {
    /// The onboarding's one prominent button: ink on a capsule, in the label colour, taller with larger type on iPad.
    func onboardingButton() -> some View { modifier(OnboardingButton()) }
}

private struct OnboardingButton: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .font(sizeClass == .regular ? .title3.weight(.semibold) : .body.weight(.semibold))
            .foregroundStyle(Color(uiColor: .systemBackground))
            .frame(maxWidth: .infinity, minHeight: sizeClass == .regular ? 60 : 52)
            .background(Capsule().fill(Color(uiColor: .label)))
            .contentShape(.capsule)
    }
}
