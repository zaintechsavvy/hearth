import AppIntents
import SwiftUI
import WidgetKit

/// One scene as a single big button, or several as a column or a grid of them.
struct SceneWidgetView: View {
    let entry: WidgetEntry<[SceneItem]>
    let family: WidgetFamily

    private var capacity: Int { family == .systemSmall ? 3 : 4 }

    var body: some View {
        Group {
            if let scenes = entry.content.map({ Array($0.prefix(capacity)) }), !scenes.isEmpty {
                if scenes.count == 1, let scene = scenes.first {
                    SceneButton(scene: scene, prominent: true)
                } else if family == .systemSmall {
                    VStack(spacing: 6) { ForEach(scenes, id: \.id) { SceneButton(scene: $0) } }
                } else {
                    let rows = (scenes.count + 1) / 2
                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(0..<rows, id: \.self) { row in
                            GridRow {
                                ForEach(0..<2, id: \.self) { column in
                                    let index = row * 2 + column
                                    if index < scenes.count { SceneButton(scene: scenes[index], tall: rows == 1) } else { Color.clear }
                                }
                            }
                        }
                    }
                }
            } else {
                WidgetMessage(text: entry.message ?? "Make a scene in Hearth to run it from here.", symbol: "sparkles")
            }
        }
        .widgetSurface()
    }
}

private struct SceneButton: View {
    let scene: SceneItem
    var prominent = false
    var tall = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Button(intent: SceneButtonIntent(scene: scene)) {
            if prominent {
                VStack(alignment: .leading, spacing: 2) {
                    badge(size: 46)
                    Spacer(minLength: 6)
                    Text(scene.name).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                    Text("Run scene").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            } else if tall {
                VStack(alignment: .leading, spacing: 0) {
                    badge(size: 34)
                    Spacer(minLength: 4)
                    Text(scene.name).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(scheme == .dark ? 0.1 : 0.06)))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                HStack(spacing: 8) {
                    badge(size: 26)
                    Text(scene.name).font(.caption.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(scheme == .dark ? 0.1 : 0.06)))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .buttonStyle(.plain)
        .invalidatableContent()
        .accessibilityLabel("Run \(scene.name)")
    }

    private func badge(size: CGFloat) -> some View {
        Image(systemName: scene.symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(mode == .fullColor ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(width: size, height: size)
            .background(Circle().fill(mode == .fullColor ? AnyShapeStyle(LinearGradient(colors: [Color.tile("violet").mix(with: .white, by: 0.3), Color.tile("violet")], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.primary.opacity(0.2))))
            .widgetAccentable()
    }
}
