import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// The timeline every Hearth widget shares: content made from the home for the widget's configuration, then finished
/// with anything fetched, such as a camera still. A button armed for a second tap gets an entry each second until it
/// lapses, so its ring counts down and it reverts on its own.
struct HomeProvider<Intent: WidgetConfigurationIntent, Content: Sendable>: AppIntentTimelineProvider {
    var make: @Sendable (Intent, HomeSnapshot) -> Content?
    var finish: @Sendable (Content) async -> Content = { $0 }
    var refresh: @Sendable (Content) -> TimeInterval = { _ in 15 * 60 }
    var armed: @Sendable (Content) -> [Date] = { _ in [] }
    var lapse: @Sendable (Content, Date) -> Content = { content, _ in content }

    func placeholder(in context: Context) -> WidgetEntry<Content> {
        WidgetEntry(content: AppGroup.cachedSnapshot().flatMap { make(Intent(), $0) })
    }

    func snapshot(for configuration: Intent, in context: Context) async -> WidgetEntry<Content> {
        await entry(configuration, cached: context.isPreview)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<WidgetEntry<Content>> {
        let entry = await entry(configuration, cached: false)
        guard let content = entry.content else { return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))) }
        let now = Date()
        let ticks = Set(armed(content).flatMap { until in (0...Int(ArmedAction.window)).map { until.addingTimeInterval(-Double($0)) } }).filter { $0 > now }.sorted()
        let entries = ticks.map { WidgetEntry(date: $0, content: lapse(content, $0)) }
        return Timeline(entries: [entry] + entries, policy: .after(now.addingTimeInterval(refresh(content))))
    }

    private func entry(_ configuration: Intent, cached: Bool) async -> WidgetEntry<Content> {
        do {
            let snapshot = try await HomeService.snapshot(cached: cached)
            guard let content = make(configuration, snapshot) else { return WidgetEntry() }
            return WidgetEntry(content: await finish(content))
        } catch let error as APIError where error.unauthorized {
            return .signedOut
        } catch {
            return WidgetEntry(message: error.localizedDescription)
        }
    }
}

/// Pictures the widgets draw: camera stills and covers, from the server with the shared token, or the demo home's own.
enum WidgetImages {
    static func still(_ camera: CameraItem) async -> Data? {
        switch AppGroup.connection {
        case .demo: return DemoCameras.samples[camera.id].flatMap { UIImage(named: $0) }.flatMap { scaled($0, width: 720) }
        case .server(let url):
            guard let snapshot = AppGroup.cachedSnapshot(), let source = CameraSource(notifying: camera.id, in: snapshot),
                  let data = try? await APIClient(server: url, token: Keychain.token()).download(source.snapshotPath),
                  let image = UIImage(data: data) else { return nil }
            return scaled(image, width: 720)
        case .signedOut: return nil
        }
    }

    static func cover(_ address: String?) async -> Data? {
        guard let address else { return nil }
        if address.hasPrefix("/demo/covers/"), let number = address.split(separator: "/").last?.split(separator: ".").first {
            return UIImage(named: "DemoCover\(number)").flatMap { scaled($0, width: 300) }
        }
        guard case .server(let url) = AppGroup.connection, let data = try? await APIClient(server: url, token: Keychain.token()).image(address), let image = UIImage(data: data) else { return nil }
        return scaled(image, width: 300)
    }

    private static func scaled(_ image: UIImage, width: CGFloat) -> Data? {
        let size = CGSize(width: width, height: (width * image.size.height / max(1, image.size.width)).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
