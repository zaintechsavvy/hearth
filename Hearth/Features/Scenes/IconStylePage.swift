import SwiftUI

/// The icon and colour of a scene or an automation, chosen as Reminders chooses a list's: the icon as it will look, a row of
/// colours under it, then the icons by what they are for, moments and rooms first, searchable. `icon` is nil for an
/// automation still wearing its trigger's symbol, `fallback`.
struct IconStylePage: View {
    @Binding var icon: String?
    @Binding var color: String
    var fallback = TileIcons.symbol(HearthScene.defaultIcon)
    var shape: MarkShape = .circle
    @State private var query = ""

    enum MarkShape {
        case circle, badge

        func outline(_ size: CGFloat) -> AnyShape {
            self == .circle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        }
    }

    static let colors = ["amber", "orange", "rose", "violet", "blue", "teal", "green", "graphite"]
    private static let first: Set<String> = ["Moments", "Rooms"]

    private var groups: [(title: String, icons: [String])] {
        let all = TileIcons.groups(matching: query)
        return all.filter { Self.first.contains($0.title) }.sorted { $0.title < $1.title } + all.filter { !Self.first.contains($0.title) }
    }

    var body: some View {
        let groups = groups
        Form {
            if query.isEmpty {
                Section {
                    VStack(spacing: Space.l) {
                        IconStyleMark(symbol: icon.map(TileIcons.symbol) ?? fallback, color: color, size: 88, shape: shape)
                            .accessibilityHidden(true)
                        HStack(spacing: 0) {
                            ForEach(Self.colors, id: \.self) { swatch($0).frame(maxWidth: .infinity) }
                        }
                    }
                    .padding(.vertical, Space.s)
                }
            }
            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: 6), spacing: Space.s) {
                        ForEach(group.icons, id: \.self) { option($0) }
                    }
                    .padding(.vertical, Space.xs)
                }
            }
        }
        .overlay { if groups.isEmpty { ContentUnavailableView.search(text: query) } }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search icons")
        .calmChange(color)
        .navigationTitle("Icon")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func swatch(_ name: String) -> some View {
        let picked = color == name
        return Button {
            Haptics.tick()
            color = name
        } label: {
            Circle()
                .fill(Color.tile(name).gradient)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                .frame(width: 30, height: 30)
                .padding(4)
                .overlay { Circle().strokeBorder(Color.primary.opacity(picked ? 0.9 : 0), lineWidth: 2) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name.capitalized)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("icon-color-\(name)")
    }

    private func option(_ name: String) -> some View {
        let picked = icon == name
        return Button {
            Haptics.tick()
            icon = name
        } label: {
            Group {
                if picked {
                    IconStyleMark(symbol: TileIcons.symbol(name), color: color, size: 48, shape: shape)
                } else {
                    Image(systemName: TileIcons.symbol(name))
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 48, height: 48)
                        .background { shape.outline(48).fill(Color(.tertiarySystemFill)) }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(TileIcons.label(name))
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("icon-\(name)")
    }
}

/// A scene's or automation's icon as it is worn: the symbol in white on its colour, as Reminders marks a list.
struct IconStyleMark: View {
    let symbol: String
    let color: String
    var size: CGFloat = 56
    var shape: IconStylePage.MarkShape = .circle

    var body: some View {
        Image(systemName: symbol)
            .symbolVariant(.fill)
            .font(.system(size: size * 0.44, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background { shape.outline(size).fill(Color.tile(color).gradient) }
            .contentTransition(.symbolEffect(.replace))
    }
}
