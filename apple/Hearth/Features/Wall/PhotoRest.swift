import SwiftUI

private struct FramePhotoList: Decodable {
    struct Photo: Decodable { var id: String; var src: String }
    var photos: [Photo]
}

/// The resting screen's photos: uploads or the Immich album from `/api/photos`, or a few painted ones in the demo home.
/// Each drifts slowly, Ken Burns style, then crossfades to the next, which is loaded ahead so the change never shows a blank.
struct PhotoRest: View {
    let settings: WallSettings
    let night: Bool
    let shown: Bool
    @Binding var empty: Bool
    @Environment(HomeStore.self) private var store
    @State private var sources: [String] = []
    @State private var images: [String: UIImage] = [:]
    @State private var index = 0

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if shown, let image = current {
                    KenBurns(image: image, seconds: settings.frameSeconds + 2, forward: index.isMultiple(of: 2), screen: proxy.size)
                        .id(index)
                        .transition(.opacity.animation(.easeInOut(duration: 1.8)))
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.62), location: 0), .init(color: .black.opacity(0.18), location: 0.45), .init(color: .clear, location: 0.7)], startPoint: .bottom, endPoint: .top)
            }
            .brightness(night ? -0.3 : 0)
        }
        .ignoresSafeArea()
        .task(id: settings.frameSource) { await load() }
        .task(id: "\(sources.count)|\(shown)") {
            guard shown, sources.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(settings.frameSeconds))
                guard !Task.isCancelled else { return }
                await fetch(index + 1)
                withAnimation(.easeInOut(duration: 1.8)) { index += 1 }
            }
        }
    }

    private var current: UIImage? { sources.isEmpty ? nil : images[sources[index % sources.count]] }

    private func load() async {
        while !Task.isCancelled {
            switch store.backend {
            case .demo:
                sources = PaintedPhoto.allCases.map(\.rawValue)
            case .server(let client):
                if let list = try? await client.get("/api/photos?source=\(settings.frameSource.rawValue)", as: FramePhotoList.self) { sources = list.photos.map(\.src) }
                else if sources.isEmpty { empty = true }
            }
            empty = sources.isEmpty
            await fetch(index)
            await fetch(index + 1)
            try? await Task.sleep(for: .seconds(15 * 60))
        }
    }

    private func fetch(_ at: Int) async {
        guard !sources.isEmpty else { return }
        let source = sources[at % sources.count]
        guard images[source] == nil else { return }
        switch store.backend {
        case .demo:
            images[source] = PaintedPhoto(rawValue: source)?.image
        case .server(let client):
            guard let data = try? await client.download(source) else { return }
            images[source] = await Task.detached { UIImage(data: data)?.preparingForDisplay() }.value
        }
        if images.count > 6, let stale = images.keys.first(where: { $0 != source && $0 != sources[index % sources.count] }) { images[stale] = nil }
    }
}

/// One photo drifting across its showing. A photo shaped unlike the screen sits whole over a blurred copy of itself instead of being cropped.
private struct KenBurns: View {
    let image: UIImage
    let seconds: Double
    let forward: Bool
    let screen: CGSize
    @State private var drifted = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let whole = abs(log((image.size.width / max(1, image.size.height)) / (screen.width / max(1, screen.height)))) > 0.35
        let start = forward ? 0.0 : 1.0, end = forward ? 1.0 : 0.0
        let t = reduce ? 0 : drifted ? end : start
        ZStack {
            if whole {
                Image(uiImage: image).resizable().scaledToFill().frame(width: screen.width, height: screen.height).clipped()
                    .scaleEffect(1.15).blur(radius: 40, opaque: true).saturation(1.2).brightness(-0.15)
            }
            Image(uiImage: image).resizable().aspectRatio(contentMode: whole ? .fit : .fill)
                .frame(width: screen.width, height: screen.height)
                .scaleEffect(1.02 + 0.1 * t)
                .offset(x: -screen.width * 0.015 * t, y: -screen.height * 0.01 * t)
        }
        .frame(width: screen.width, height: screen.height)
        .clipped()
        .onAppear { withAnimation(.linear(duration: seconds)) { drifted = true } }
    }
}

/// The demo home's photos: dusk over water, a forest morning, and a desert evening, painted so the demo needs no files.
private enum PaintedPhoto: String, CaseIterable {
    case dusk, forest, desert

    @MainActor var image: UIImage? {
        let renderer = ImageRenderer(content: scene.frame(width: 1600, height: 1100))
        renderer.scale = 1
        return renderer.uiImage
    }

    @ViewBuilder private var scene: some View {
        switch self {
        case .dusk:
            ZStack {
                LinearGradient(colors: [Color(hex: "#1b2a4a"), Color(hex: "#c0587a"), Color(hex: "#f6b26b")], startPoint: .top, endPoint: .center)
                Circle().fill(Color(hex: "#ffe1a8")).frame(width: 220).blur(radius: 6).offset(x: 260, y: 40)
                LinearGradient(colors: [Color(hex: "#d98a7a"), Color(hex: "#20304f")], startPoint: .top, endPoint: .bottom).frame(height: 480).frame(maxHeight: .infinity, alignment: .bottom)
                Capsule().fill(Color(hex: "#ffe1a8").opacity(0.5)).frame(width: 340, height: 10).offset(x: 260, y: 140).blur(radius: 4)
            }
        case .forest:
            ZStack {
                LinearGradient(colors: [Color(hex: "#d9ead3"), Color(hex: "#7fa889")], startPoint: .top, endPoint: .bottom)
                ForEach(0..<14, id: \.self) { tree in
                    let x = CGFloat(tree) * 125 - 800, height = CGFloat(500 + (tree * 137) % 420)
                    Triangle().fill(Color(hex: tree.isMultiple(of: 2) ? "#2f5a3c" : "#3f6e4a").opacity(0.9))
                        .frame(width: 220, height: height).offset(x: x, y: 550 - height / 2)
                }
                Color.white.opacity(0.18).blur(radius: 60).frame(height: 300).offset(y: 120)
            }
        case .desert:
            ZStack {
                LinearGradient(colors: [Color(hex: "#3b2c5e"), Color(hex: "#e07a5f"), Color(hex: "#f2cc8f")], startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(hex: "#fff1c9")).frame(width: 160).offset(x: -320, y: 60)
                Ellipse().fill(Color(hex: "#a0522d")).frame(width: 2200, height: 700).offset(x: 300, y: 520)
                Ellipse().fill(Color(hex: "#7a3b22")).frame(width: 2000, height: 600).offset(x: -500, y: 600)
            }
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
