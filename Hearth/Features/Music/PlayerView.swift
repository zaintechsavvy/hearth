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

    private var player: Player? {
        guard case .mediaPlayer(let player)? = store.snapshot?.device(playerId) else { return nil }
        return music.shown(player)
    }

    var body: some View {
        Group {
            if let player {
                GeometryReader { proxy in
                    Group {
                        if beside, let panel {
                            besidePanel(panel, player, size: proxy.size)
                        } else {
                            content(player, size: proxy.size, wide: proxy.size.width > 700 && proxy.size.width > proxy.size.height)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .animation(.calm, value: panel)
                }
                .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { beside = $0 }
                .background { backdrop }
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

    @ViewBuilder private func content(_ player: Player, size: CGSize, wide: Bool) -> some View {
        let column = min(size.width, 560)
        let side = wide ? min(size.height * 0.62, size.width * 0.42) : min(column - 56, size.height * 0.5)
        VStack(spacing: 0) {
            header(player)
            VStack(spacing: 0) {
                if wide {
                    HStack(spacing: 56) {
                        if showsCover { cover(player, side: side).transition(.scale(scale: 0.8).combined(with: .opacity)) }
                        VStack(spacing: 0) {
                            if showsCover { titleRow(player) } else { bare(player) }
                            controls(player)
                        }
                        .frame(maxWidth: 480)
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    if showsCover {
                        Spacer(minLength: 8)
                        cover(player, side: side).transition(.scale(scale: 0.8).combined(with: .opacity))
                        Spacer(minLength: 8)
                        titleRow(player)
                    } else {
                        bare(player).frame(maxHeight: .infinity)
                    }
                    controls(player)
                }
                footer(player, roomy: column > 500).padding(.top, wide ? 8 : 22)
            }
            .frame(maxWidth: wide ? .infinity : 560)
        }
        .padding(.horizontal, wide ? 48 : 28)
        .padding(.bottom, 12)
        .animation(.calm, value: showsCover)
    }

    /// The player in a column with the open panel beside it, as the web lays out a wide screen.
    private func besidePanel(_ panel: Panel, _ player: Player, size: CGSize) -> some View {
        let column = min(max(size.width * 0.4, 360), 460)
        let side = min(column - 40, size.height * 0.4)
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        return HStack(spacing: 28) {
            VStack(spacing: 0) {
                header(player)
                Spacer(minLength: 12)
                if showsCover {
                    cover(player, side: side).transition(.opacity)
                    titleRow(player)
                } else {
                    bare(player).frame(maxHeight: .infinity)
                }
                controls(player)
                Spacer(minLength: 12)
                footer(player, roomy: column >= 440)
            }
            .frame(width: column)
            panelContent(panel, player)
                .environment(store)
                .environment(music)
                .background(.thinMaterial, in: shape)
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.08)) }
                .shadow(color: .black.opacity(0.12), radius: 24, y: 10)
                .padding(.vertical, 8)
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .id(panel)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 12)
        .animation(.calm, value: showsCover)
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
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.top, 6)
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
            Transport(player: player, size: .large, onSkip: SeekController.seekable(player) ? { side in seek.tap(side, player: player, music: music, immediate: true) } : nil)
                .padding(.vertical, 18)
            if player.can.volume { VolumeSlider(player: player) }
        }
    }

    private func footer(_ player: Player, roomy: Bool) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                footButton("Library", symbol: "square.stack", panel: .library, iconOnly: !roomy)
                footButton("Up next", symbol: "list.bullet", panel: .queue, iconOnly: !roomy)
                footButton(Speakers.playingOn(player), symbol: "hifispeaker", panel: .speakers)
                    .accessibilityLabel("Playing on \(Speakers.playingOn(player)). Choose where it plays")
            }
        }
    }

    private func footButton(_ title: String, symbol: String, panel: Panel, iconOnly: Bool = false) -> some View {
        let open = beside && self.panel == panel
        return Button {
            Haptics.tap()
            self.panel = self.panel == panel ? nil : panel
            detent = panel == .library ? .large : .medium
        } label: {
            Group {
                if iconOnly { Image(systemName: symbol) } else { Label(title, systemImage: symbol) }
            }
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .frame(maxWidth: panel == .speakers ? .infinity : nil)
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
        let close = { self.panel = nil }
        switch panel {
        case .library: LibraryView(player: player, onSpeakers: beside ? { self.panel = .speakers } : nil, onClose: close)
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
}

