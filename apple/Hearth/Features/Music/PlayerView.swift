import SwiftUI

/// The open player, over a backdrop drawn from the cover. A double tap on either half of the cover seeks ten seconds and
/// further taps add to it; a single tap waits a moment, then hides the cover for the centred layout, whose title brings it
/// back. Library, Up next, and the speakers open in a panel beside it where there is room, and in a sheet otherwise.
struct PlayerView: View {
    enum Panel: String, Identifiable {
        case library, queue, speakers
        var id: String { rawValue }
    }

    let playerId: String
    @Environment(HomeStore.self) private var store
    @Environment(MusicStore.self) private var music
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @AppStorage("playerCover") private var showsCover = true
    @State private var seek = SeekController()
    @State private var art: LoadedArt?
    @State private var panel = UserDefaults.standard.string(forKey: "playerPanel").flatMap(Panel.init(rawValue:))
    @State private var beside = UIDevice.current.userInterfaceIdiom == .pad
    @State private var detent = PresentationDetent.large
    private let phone = UIDevice.current.userInterfaceIdiom == .phone

    private var player: Player? {
        guard case .mediaPlayer(let player)? = store.snapshot?.device(playerId) else { return nil }
        return music.shown(player)
    }

    var body: some View {
        Group {
            if let player {
                GeometryReader { proxy in
                    let drawer = beside ? panel : nil
                    let column = min(max(proxy.size.width * 0.4, 360), 460)
                    HStack(spacing: 0) {
                        let width = drawer == nil ? proxy.size.width : column
                        content(player, size: CGSize(width: width, height: proxy.size.height), wide: width > 700 && width > proxy.size.height)
                            .frame(width: width)
                        if let drawer {
                            drawerContent(drawer, player)
                                .padding(.vertical, 8)
                                .padding(.trailing, 32)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                }
                .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { beside = $0 }
                .background { backdrop }
                .ignoresSafeArea(.keyboard)
                .artwork(player.artwork, into: $art)
                .sheet(item: Binding(get: { beside ? nil : panel }, set: { if !beside { panel = $0 } })) { panel in sheet(panel, player) }
            } else {
                ContentUnavailableView("This player is gone", systemImage: "hifispeaker.slash")
                    .overlay(alignment: .topLeading) { closeButton.padding(20) }
            }
        }
        .onAppear { music.watching += 1 }
        .onDisappear { music.watching -= 1 }
        .accessibilityAction(.escape) { dismiss() }
    }

    // MARK: Layout

    /// One arrangement that only changes its stack, so the cover and controls glide between side by side and stacked as a
    /// drawer opens or the window turns, rather than being rebuilt.
    private func content(_ player: Player, size: CGSize, wide: Bool) -> some View {
        let column = min(size.width, 560)
        let side = wide ? min(size.height * 0.62, size.width * 0.42) : min(column - 56, size.height * (panel != nil && beside ? 0.42 : 0.5))
        let layout = wide ? AnyLayout(HStackLayout(spacing: 56)) : AnyLayout(VStackLayout(spacing: 0))
        return VStack(spacing: 0) {
            header(player)
            VStack(spacing: 0) {
                layout {
                    if showsCover {
                        cover(player, side: side)
                            .frame(maxHeight: wide ? nil : .infinity)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                            .zIndex(1)
                    }
                    VStack(spacing: 0) {
                        if showsCover { titleRow(player) } else { bare(player).frame(maxHeight: .infinity) }
                        controls(player)
                    }
                    .frame(maxWidth: wide ? 480 : nil)
                }
                .frame(maxHeight: wide ? .infinity : nil)
                footer(player).padding(.top, wide ? 8 : 22)
            }
            .frame(maxWidth: wide ? .infinity : 560)
        }
        .padding(.horizontal, wide ? 48 : 28)
        .padding(.bottom, 12)
        .animation(Motion.gentle, value: showsCover)
    }

    /// The open panel beside the player on a wide screen. The drawer stays put while its page changes, which crossfades with a
    /// short slide.
    private func drawerContent(_ panel: Panel, _ player: Player) -> some View {
        let shape = Radius.card(Radius.large)
        return ZStack {
            panelContent(panel, player)
                .environment(store)
                .environment(music)
                .id(panel)
                .transition(UIAccessibility.isReduceMotionEnabled ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 24)), removal: .opacity.combined(with: .offset(x: -24))))
        }
        .background { panelBackground }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.primary.opacity(0.08)) }
        .shadow(color: .black.opacity(0.12), radius: 24, y: 10)
    }

    private func header(_ player: Player) -> some View {
        HStack {
            closeButton
            Spacer()
            VStack(spacing: 1) {
                Text("Playing on").font(.caption2.weight(.medium)).foregroundStyle(.secondary).textCase(.uppercase)
                Text(Speakers.playingOn(player)).font(.footnote.weight(.semibold)).lineLimit(1)
            }
            Spacer()
            options(player)
        }
        .padding(.top, 6)
    }

    private func options(_ player: Player) -> some View {
        Menu {
            Button(player.shuffle == true ? "Turn Shuffle Off" : "Shuffle", systemImage: "shuffle") { music.act(player, .shuffle(player.shuffle != true)) }
                .disabled(!player.can.shuffle)
            Picker("Repeat", systemImage: "repeat", selection: Binding(get: { player.repeat ?? .off }, set: { music.act(player, .repeat($0)) })) {
                Text("Off").tag(RepeatMode.off)
                Text("All").tag(RepeatMode.all)
                Text("This track").tag(RepeatMode.one)
            }
            .pickerStyle(.menu)
            .disabled(!player.can.repeat)
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("More")
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Close the player")
    }

    private func cover(_ player: Player, side: CGFloat) -> some View {
        ArtworkView(address: player.artwork, radius: side * 0.06)
            .frame(width: side, height: side)
            .overlay { SeekFlash(flash: seek.flash).clipShape(RoundedRectangle(cornerRadius: side * 0.06, style: .continuous)) }
            .shadow(color: (art?.tint ?? .black).opacity(scheme == .dark ? 0.55 : 0.4), radius: side * 0.12, y: side * 0.06)
            .scaleEffect(player.playing || player.title == nil ? 1 : 0.88)
            .animation(.smooth(duration: 0.45), value: player.playing)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                seek.tap(SeekSide.of(location.x, width: side), player: player, music: music) { showsCover = false }
            }
            .accessibilityElement()
            .accessibilityLabel("Cover. Double tap a side to seek ten seconds")
            .accessibilityAction(named: "Hide the cover") { showsCover = false }
    }

    private func titleRow(_ player: Player) -> some View {
        HStack {
            TrackText(player: player, titleFont: .title2.weight(.bold), detailFont: .title3, album: true)
            Spacer(minLength: 0)
        }
        .padding(.top, 20)
    }

    /// The coverless layout: the title large in the middle, a tap on it bringing the cover back, and both halves seeking.
    private func bare(_ player: Player) -> some View {
        GeometryReader { proxy in
            ZStack {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { location in
                        seek.tap(SeekSide.of(location.x, width: proxy.size.width), player: player, music: music)
                    }
                SeekFlash(flash: seek.flash, onCover: false)
                Button { showsCover = true } label: {
                    TrackText(player: player, titleFont: .system(size: 40, weight: .bold), detailFont: .title2, album: true, alignment: .center)
                        .padding(.horizontal, 24)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows the cover")
            }
        }
        .frame(minHeight: 200)
        .transition(.opacity)
    }

    private func controls(_ player: Player) -> some View {
        VStack(spacing: 0) {
            Timeline(player: player).padding(.top, 22)
            Transport(player: player, size: .full).padding(.vertical, 20)
            if player.can.volume { VolumeSlider(player: player) }
        }
    }

    @ViewBuilder private func footer(_ player: Player) -> some View {
        if phone { phoneFooter(player) } else { padFooter(player) }
    }

    /// Library, the speaker and Up next as quiet glyphs spread across the bottom; the header names the speaker.
    private func phoneFooter(_ player: Player) -> some View {
        HStack(spacing: 0) {
            footGlyph("Library", symbol: "square.stack", panel: .library)
            footGlyph("Playing on \(Speakers.playingOn(player)). Choose where it plays", symbol: "hifispeaker", panel: .speakers)
            footGlyph("Up next", symbol: "list.bullet", panel: .queue)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .feedback(trigger: panel) { $1 != nil }
    }

    private func footGlyph(_ label: String, symbol: String, panel: Panel) -> some View {
        Button {
            detent = panel == .library ? .large : .medium
            self.panel = panel
        } label: {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium)).frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityLabel(label)
    }

    /// Library, Up next and the speaker, labelled while the speaker's whole name fits beside them, then as icons, then
    /// with the speaker on a row of its own.
    private func padFooter(_ player: Player) -> some View {
        let speaker = footButton(Speakers.playingOn(player), symbol: "hifispeaker", panel: .speakers)
            .accessibilityLabel("Playing on \(Speakers.playingOn(player)). Choose where it plays")
        return GlassEffectContainer(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { panelButtons(iconOnly: false); speaker }.lineLimit(1)
                HStack(spacing: 10) { panelButtons(iconOnly: true); speaker }.lineLimit(1)
                VStack(spacing: 10) {
                    speaker.lineLimit(2)
                    HStack(spacing: 10) { panelButtons(iconOnly: false) }
                }
            }
        }
    }

    @ViewBuilder private func panelButtons(iconOnly: Bool) -> some View {
        footButton("Library", symbol: "square.stack", panel: .library, iconOnly: iconOnly)
        footButton("Up next", symbol: "list.bullet", panel: .queue, iconOnly: iconOnly)
    }

    private func footButton(_ title: String, symbol: String, panel: Panel, iconOnly: Bool = false) -> some View {
        let open = beside && self.panel == panel
        return Button {
            Haptics.tap()
            detent = panel == .library ? .large : .medium
            let next = self.panel == panel ? nil : panel
            if beside { withAnimation(Motion.reduced(Motion.drawer)) { self.panel = next } } else { self.panel = next }
        } label: {
            Group {
                if iconOnly { Image(systemName: symbol) } else { Label(title, systemImage: symbol) }
            }
                .font(.subheadline.weight(.medium))
                .frame(minWidth: iconOnly ? 30 : nil)
                .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .glassEffect(open ? .regular.tint(Color.primary.opacity(0.22)).interactive() : .regular.interactive(), in: .capsule)
        .accessibilityLabel(title)
        .accessibilityAddTraits(open ? .isSelected : [])
    }

    @ViewBuilder private func panelContent(_ panel: Panel, _ player: Player) -> some View {
        let close = { withAnimation(Motion.reduced(Motion.drawer)) { self.panel = nil } }
        switch panel {
        case .library: LibraryView(player: player, onSpeakers: beside ? { withAnimation(Motion.reduced(Motion.drawer)) { self.panel = .speakers } } : nil, zooms: beside, onClose: close)
        case .queue: UpNextView(player: player, onClose: close)
        case .speakers:
            NavigationStack {
                ScrollView { SpeakerPicker(player: player).padding(.horizontal, 20).padding(.vertical, 12) }
                    .navigationTitle(player.group.count > 1 ? "Playing on \(player.group.count) speakers" : "Play on")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .topBarLeading) { Button(role: .close, action: close) } }
                    .containerBackground(.clear, for: .navigation)
            }
        }
    }

    private func sheet(_ panel: Panel, _ player: Player) -> some View {
        panelContent(panel, player)
            .environment(store)
            .environment(music)
            .presentationDetents([.medium, .large], selection: $detent)
            .presentationDragIndicator(.visible)
            .presentationBackground { panelBackground }
    }

    // MARK: Backdrop

    private var backdrop: some View {
        Color(uiColor: .systemBackground)
            .overlay {
                if let art {
                    Image(uiImage: art.image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 90)
                        .saturation(1.5)
                        .opacity(scheme == .dark ? 0.75 : 0.6)
                        .transition(.opacity)
                }
            }
            .overlay {
                LinearGradient(colors: [(art?.tint ?? .clear).opacity(scheme == .dark ? 0.35 : 0.3), .clear, (scheme == .dark ? Color.black : .white).opacity(0.45)], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
            .ignoresSafeArea()
    }

    /// Library, Up next, and the speakers sit on the same frosted backdrop in a sheet and beside the player, so the cover's
    /// colour shows through every panel alike.
    private var panelBackground: some View {
        backdrop
            .overlay { Rectangle().fill(.regularMaterial).ignoresSafeArea() }
            .overlay { (scheme == .dark ? Color.black : .white).opacity(0.3).ignoresSafeArea() }
    }
}

