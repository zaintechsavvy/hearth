import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// A camera's latest still, full bleed, with its name and when it was taken. A tap opens it live in Hearth.
struct CameraWidgetView: View {
    struct Content: Sendable {
        var camera: CameraItem
        var still: Data?
        var takenAt: Date
    }

    let entry: WidgetEntry<Content>
    let family: WidgetFamily

    var body: some View {
        if let content = entry.content {
            Group {
                switch family {
                case .accessoryCircular, .accessoryRectangular, .accessoryInline: CameraAccessory(content: content, family: family)
                default: CameraFrame(content: content, family: family)
                }
            }
            .widgetURL(CameraLink.url(content.camera.id))
        } else {
            AccessoryOr(family: family, symbol: "video", text: entry.message ?? "Choose a camera in Edit Widget.").padding(family.isAccessory ? 0 : 16)
        }
    }
}

/// The link a camera widget opens, which the app answers by showing that camera live.
enum CameraLink {
    static func url(_ id: String) -> URL? {
        var components = URLComponents()
        components.scheme = "hearth"
        components.host = "camera"
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        return components.url
    }

    static func camera(_ url: URL) -> String? {
        guard url.scheme == "hearth", url.host == "camera" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
    }
}

extension WidgetFamily {
    var isAccessory: Bool { [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(self) }
}

private struct Still: View {
    let data: Data?

    var body: some View {
        if let image = data.flatMap(UIImage.init(data:)) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill()
        } else {
            ZStack {
                Color.primary.opacity(0.08)
                Image(systemName: "video.slash").font(.title2).foregroundStyle(.secondary)
            }
        }
    }
}

private struct CameraFrame: View {
    let content: CameraWidgetView.Content
    let family: WidgetFamily

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { Still(data: content.still) }
            .clipped()
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom).frame(height: family == .systemSmall ? 70 : 84)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(content.camera.name).font(family == .systemSmall ? .subheadline.weight(.semibold) : .headline).lineLimit(1).minimumScaleFactor(0.8)
                        Text(content.takenAt, style: .time).font(.caption).opacity(0.85).contentTransition(.numericText())
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "play.fill").font(.caption.weight(.bold)).frame(width: 26, height: 26).background(Circle().fill(.black.opacity(0.35)))
                }
                .foregroundStyle(.white)
                .padding(family == .systemSmall ? 12 : 14)
            }
            .contentShape(Rectangle())
            .containerBackground(for: .widget) { Color.black }
            .transition(.opacity)
    }
}

private struct CameraAccessory: View {
    let content: CameraWidgetView.Content
    let family: WidgetFamily

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        Image(systemName: "video.fill").font(.title3).widgetAccentable()
                        Text(content.takenAt, style: .time).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(4)
                }
            case .accessoryInline:
                Label(content.camera.name, systemImage: "video.fill")
            default:
                HStack(spacing: 8) {
                    Color.clear
                        .overlay { Still(data: content.still) }
                        .frame(width: 64)
                        .clipShape(.rect(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(content.camera.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8).widgetAccentable()
                        Text(content.takenAt, style: .time).font(.caption)
                        if let room = content.camera.room { Text(room).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}
